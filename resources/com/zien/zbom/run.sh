#!/bin/sh
# Z-BOM SBOM 진단 — Jenkins 공유 라이브러리 실행부. 에이전트에 curl·jq·git 필요.
# git-tracked 소스를 아카이브해 /api/ci/scan 에 제출하고, 완료까지 폴링한 뒤 빌드 리포트를 출력한다.
set -eu
U="${ZBOM_URL%/}"

echo "z-bom: archiving git-tracked source (path=${ZBOM_PATH})"
if [ "$ZBOM_PATH" = "." ]; then
  git archive --format=zip -o /tmp/zbom-src.zip HEAD
else
  git archive --format=zip -o /tmp/zbom-src.zip HEAD -- "$ZBOM_PATH"
fi

IDEM="${ZBOM_REPO}:${ZBOM_TYPE}:${ZBOM_COMMIT}"
echo "z-bom: submitting -> ${U}/api/ci/scan (repo=${ZBOM_REPO} type=${ZBOM_TYPE} ref=${ZBOM_REF})"
SUBMIT=$(curl -fsS -X POST "${U}/api/ci/scan" \
  -H "Authorization: Token ${ZBOM_TOKEN}" \
  -H "Idempotency-Key: ${IDEM}" \
  -F source=JENKINS \
  -F "repo=${ZBOM_REPO}" \
  -F "type=${ZBOM_TYPE}" \
  -F "commit=${ZBOM_COMMIT}" \
  -F "branch=${ZBOM_BRANCH}" \
  -F "trigger=${ZBOM_TRIGGER}" \
  -F "ref=${ZBOM_REF}" \
  -F "file=@/tmp/zbom-src.zip") || { echo "z-bom: submit failed" >&2; exit 1; }

# 비활성(연동 일시중지) repo면 서버가 skipped 반환 → 통과 처리
if [ "$(echo "$SUBMIT" | jq -r '.skipped // false')" = "true" ]; then
  echo "z-bom: integration paused (skipped: $(echo "$SUBMIT" | jq -r '.reason // ""')) — nothing to do"
  exit 0
fi
RID=$(echo "$SUBMIT" | jq -r '.analysisRunId // empty')
[ -n "$RID" ] || { echo "z-bom: no analysisRunId -> $SUBMIT" >&2; exit 1; }
echo "z-bom: analysis run ${RID} (idempotent=$(echo "$SUBMIT" | jq -r '.idempotent // false'))"

if [ "${ZBOM_WAIT}" != "true" ]; then echo "z-bom: submitted (wait=false)"; exit 0; fi

# 완료까지 폴링
DEADLINE=$(( $(date +%s) + ZBOM_TIMEOUT ))
STATUS=UNKNOWN
while : ; do
  RUN=$(curl -fsS "${U}/api/analysis-runs/${RID}" -H "Authorization: Token ${ZBOM_TOKEN}") || { echo "z-bom: poll failed" >&2; break; }
  STATUS=$(echo "$RUN" | jq -r '.status // "UNKNOWN"')
  echo "z-bom: status=${STATUS}"
  case "$STATUS" in COMPLETED|FAILED) break ;; esac
  [ "$(date +%s)" -lt "$DEADLINE" ] || { echo "z-bom: timeout after ${ZBOM_TIMEOUT}s (status=${STATUS})" >&2; break; }
  sleep "$ZBOM_POLL"
done

RESULT=$(curl -fsS "${U}/api/analysis-runs/${RID}/result" -H "Authorization: Token ${ZBOM_TOKEN}" || echo '{}')
crit=$(echo "$RESULT" | jq -r '.cveSeverity.CRITICAL // 0')
high=$(echo "$RESULT" | jq -r '.cveSeverity.HIGH // 0')
med=$(echo "$RESULT"  | jq -r '.cveSeverity.MEDIUM // 0')
low=$(echo "$RESULT"  | jq -r '.cveSeverity.LOW // 0')
total=$(echo "$RESULT" | jq -r '.totalCve // 0')
sbom=$(echo "$RESULT" | jq -r '.sbomCount // 0')
hbom=$(echo "$RESULT" | jq -r '.hbomCount // 0')
pid=$(echo "$RESULT" | jq -r '.projectId // empty')
ptype=$(echo "$RESULT" | jq -r '.type // ""')
case "$ptype" in
  SOURCE_CODE) ptype_label="소스코드" ;;
  FIRMWARE) ptype_label="펌웨어" ;;
  *) ptype_label="${ptype:--}" ;;
esac
report=""
[ -n "$pid" ] && report="${ZBOM_WEB_URL:-$U}/inspection/${pid}/summary"

# 빌드 리포트(콘솔)
echo "=================== Z-BOM SBOM 진단 결과 · ${STATUS} ==================="
echo "  점검유형 : ${ptype_label}"
echo "  컴포넌트 : SBOM ${sbom} · HBOM ${hbom}"
echo "  취약점   : Critical ${crit} · High ${high} · Medium ${med} · Low ${low} (총 ${total})"
[ -n "$report" ] && echo "  보고서   : ${report}"
echo "======================================================================="

# 빌드 페이지 설명(plain 한 줄)
DESC="Z-BOM ${ptype_label} · SBOM ${sbom}/HBOM ${hbom} · CVE C${crit} H${high} M${med} L${low}"
[ -n "$report" ] && DESC="${DESC} · ${report}"
printf '%s' "$DESC" > .zbom-desc.txt

[ "$STATUS" = "FAILED" ] && { echo "z-bom: analysis failed" >&2; exit 1; }

# fail-on 게이트(해당 심각도 이상 CVE 존재 시 빌드 실패)
case "$ZBOM_FAIL_ON" in
  critical) gate=$crit ;;
  high) gate=$(( crit + high )) ;;
  medium) gate=$(( crit + high + med )) ;;
  low) gate=$(( crit + high + med + low )) ;;
  *) gate=0 ;;
esac
if [ "$ZBOM_FAIL_ON" != "none" ] && [ "$gate" -gt 0 ]; then
  echo "z-bom: fail-on=${ZBOM_FAIL_ON} matched ${gate} CVE(s)" >&2; exit 1
fi
echo "z-bom: done"
