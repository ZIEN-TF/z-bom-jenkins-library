# z-bom-jenkins-library

Z-BOM SBOM 진단을 Jenkins 파이프라인에서 한 줄로 실행하는 **Global Pipeline Library**입니다.
GitHub Action(`ZIEN-TF/z-bom-action`) · GitLab Component(`zien-oss/z-bom-action`)의 Jenkins 대응물로,
`git archive` → `POST /api/ci/scan` → 완료 폴링 → **빌드 리포트** 출력을 `zbomCheck` step으로 제공합니다.

## 요구 사항
- 에이전트에 `git`, `curl`, `jq` 설치.
- Jenkins Credentials(Secret text)에 **`Z_BOM_TOKEN`**(서버 발급 CI 토큰) 등록.

## 설치 (둘 중 하나)

### A. Global Pipeline Library 등록 (관리자 1회)
Manage Jenkins → System → **Global Pipeline Libraries** → Add
- Name: `z-bom`
- Default version: `v1`
- Retrieval: Modern SCM → Git → `https://github.com/ZIEN-TF/z-bom-jenkins-library.git`

이후 Jenkinsfile 상단:
```groovy
@Library('z-bom@v1') _
```

### B. 동적 로드 (관리자 등록 없이)
```groovy
library identifier: 'z-bom@v1',
  retriever: modernSCM([$class: 'GitSCMSource',
    remote: 'https://github.com/ZIEN-TF/z-bom-jenkins-library.git'])
```

> 폐쇄망: 이 저장소를 사내 Git에 미러하고 위 URL만 사내 주소로 바꾸세요.

## 사용
```groovy
@Library('z-bom@v1') _
pipeline {
  agent any
  stages {
    stage('Z-BOM') {
      steps {
        zbomCheck url: env.Z_BOM_URL,        // 러너 → Z-BOM API
                  webUrl: env.Z_BOM_WEB_URL, // 보고서 링크(웹 UI, 선택)
                  token: 'Z_BOM_TOKEN',      // Secret text credentials ID
                  type: 'firmware'           // firmware | code
      }
    }
  }
}
```

## `zbomCheck` 인자
| 인자 | 기본값 | 설명 |
|---|---|---|
| `url` | `env.Z_BOM_URL` | Z-BOM 서버 주소(러너 도달) — 필수 |
| `webUrl` | `env.Z_BOM_WEB_URL` / `url` | 보고서 링크용 웹 UI 주소 |
| `token` | `Z_BOM_TOKEN` | Secret text **credentials ID** |
| `type` | `code` | `code` \| `firmware` |
| `path` | `.` | 아카이브할 소스 경로 |
| `repo` | GIT_URL에서 추정 | 점검대상 repo명(제품 매핑 키) |
| `trigger` | `push` | 트리거 라벨 |
| `wait` | `true` | 완료까지 대기 |
| `timeout` | `1800` | 대기 최대 초 |
| `pollInterval` | `10` | 상태 폴링 간격(초) |
| `failOn` | `none` | `critical`\|`high`\|`medium`\|`low`\|`none` — 해당 심각도 이상 CVE 시 빌드 실패 |

## 출력
- 콘솔에 진단 요약(점검유형 · 컴포넌트 SBOM/HBOM · 취약점 · 보고서 링크).
- 빌드 페이지 설명(`currentBuild.description`)에 한 줄 요약.
- `commit`·`branch`·`ref(build #<번호>)`는 Jenkins 환경변수에서 자동 사용.
