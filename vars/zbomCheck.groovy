#!/usr/bin/env groovy
// Z-BOM SBOM 진단 — Jenkins 공유 라이브러리 step.
// 사용:
//   @Library('z-bom@v1') _
//   zbomCheck url: env.Z_BOM_URL, webUrl: env.Z_BOM_WEB_URL, token: 'Z_BOM_TOKEN', type: 'code'
// (git archive → /api/ci/scan 제출 → 완료까지 폴링 → 빌드 리포트/설명 출력. 에이전트에 curl·jq 필요.)

def call(Map args = [:]) {
  String url       = (args.url ?: env.Z_BOM_URL ?: '').toString().trim()
  String webUrl    = (args.webUrl ?: env.Z_BOM_WEB_URL ?: '').toString().trim()
  String tokenCred = (args.token ?: 'Z_BOM_TOKEN').toString()   // Secret text credentials ID
  String type      = (args.type ?: 'code').toString()
  String path      = (args.path ?: '.').toString()
  boolean doWait   = args.containsKey('wait') ? (args.wait as boolean) : true
  int timeoutSec   = (args.timeout ?: 1800) as int
  int pollSec      = (args.pollInterval ?: 10) as int
  String failOn    = (args.failOn ?: 'none').toString()     // critical|high|medium|low|none
  String repo      = (args.repo ?: zbomRepo()).toString()
  String trigger   = (args.trigger ?: 'push').toString()

  if (!url) { error 'zbomCheck: url (또는 env.Z_BOM_URL)이 필요합니다.' }

  withCredentials([string(credentialsId: tokenCred, variable: 'ZBOM_TOKEN')]) {
    withEnv([
      "ZBOM_URL=${url}",
      "ZBOM_WEB_URL=${webUrl}",
      "ZBOM_TYPE=${type}",
      "ZBOM_PATH=${path}",
      "ZBOM_REPO=${repo}",
      "ZBOM_COMMIT=${env.GIT_COMMIT ?: ''}",
      "ZBOM_BRANCH=${env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''}",
      "ZBOM_REF=build #${env.BUILD_NUMBER ?: '?'}",
      "ZBOM_TRIGGER=${trigger}",
      "ZBOM_WAIT=${doWait}",
      "ZBOM_TIMEOUT=${timeoutSec}",
      "ZBOM_POLL=${pollSec}",
      "ZBOM_FAIL_ON=${failOn}",
    ]) {
      String script = libraryResource('com/zien/zbom/run.sh')
      writeFile file: '.zbom-run.sh', text: script
      int code = sh(script: 'sh .zbom-run.sh', returnStatus: true)
      // 빌드 페이지에 요약 노출(있으면)
      if (fileExists('.zbom-desc.txt')) {
        currentBuild.description = readFile('.zbom-desc.txt').trim()
      }
      if (code != 0) { error "zbomCheck: 실패 (exit ${code})" }
    }
  }
}

// GIT_URL에서 repo명 추정(owner/name의 마지막 조각, .git 제거). 없으면 JOB_NAME.
private String zbomRepo() {
  String g = (env.GIT_URL ?: env.GIT_URL_1 ?: '').toString()
  if (g) { return g.tokenize('/').last().replaceAll(/\.git$/, '') }
  return (env.JOB_NAME ?: 'jenkins-job').toString()
}
