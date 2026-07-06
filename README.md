# z-bom-jenkins-library

Z-BOM SBOM/HBOM 진단을 Jenkins 파이프라인에서 `zbomScan(...)` 한 단계로 실행하는 **Jenkins Shared Library**입니다.

별도의 Z-BOM 전용 Jenkins 플러그인을 설치하지 않고, 이 GitHub 저장소를 Jenkins Shared Library로 등록하거나 Jenkinsfile에서 동적으로 불러와 사용할 수 있습니다.

## 요구 사항

Jenkins 에이전트에 다음 명령어가 설치되어 있어야 합니다.

* `git`
* `curl`

또한 Jenkins Pipeline과 Shared Library 기능을 사용할 수 있어야 합니다.

## Credentials 설정

Manage Jenkins → Credentials에서 다음 값을 **Secret text** 형식으로 등록합니다.

| Credentials ID  | 저장할 값          | 설명                             |
| --------------- | -------------- | ------------------------------ |
| `Z_BOM_URL`     | Z-BOM API URL  | Jenkins 에이전트가 접근할 Z-BOM API 주소 |
| `Z_BOM_TOKEN`   | Z-BOM CI Token | Z-BOM 서버에서 발급한 CI 인증 토큰        |
| `Z_BOM_WEB_URL` | Z-BOM Web URL  | 빌드 결과에 표시할 보고서 웹 UI 주소         |

Docker 컨테이너 안에서 실행 중인 Jenkins가 호스트 PC의 Z-BOM 서버에 접근하는 경우 `Z_BOM_URL`에는 일반적으로 다음 주소를 등록합니다.

```text
http://host.docker.internal:8000
```

`Z_BOM_URL`과 `Z_BOM_WEB_URL`은 서로 다르게 설정할 수 있습니다.

예를 들어 Jenkins 에이전트는 내부 주소로 API를 호출하고, 사용자는 외부에서 접근 가능한 웹 주소로 보고서를 열 수 있습니다.

## 설치

다음 두 가지 방법 중 하나를 사용합니다.

### A. Global Pipeline Library 등록

Jenkins 관리자가 한 번만 등록하면 여러 Jenkins Pipeline에서 공통으로 사용할 수 있습니다.

Manage Jenkins → System → Global Pipeline Libraries → Add에서 다음과 같이 설정합니다.

* Name: `zbom-lib`
* Default version: `main`
* Retrieval method: `Modern SCM`
* SCM: `Git`
* Project repository: `https://github.com/ZIEN-TF/z-bom-jenkins-library.git`

이후 Jenkinsfile 상단에서 라이브러리를 불러옵니다.

```groovy
@Library('zbom-lib') _
```

특정 브랜치나 태그를 명시적으로 사용하려면 다음과 같이 작성할 수도 있습니다.

```groovy
@Library('zbom-lib@main') _
```

이 경우 Jenkins의 Global Pipeline Library 설정에서 **Allow default version to be overridden** 옵션을 활성화해야 합니다.

### B. 동적 로드

Jenkins Global Pipeline Libraries에 미리 등록하지 않고 Jenkinsfile에서 저장소를 직접 지정할 수도 있습니다.

Jenkins Global Pipeline Library에 관리자가 사전 등록하지 않아도 사용할 수 있습니다. 
단, Shared Library는 Groovy Sandbox 안에서 실행되며, 허용되지 않은 Jenkins 내부 API나 Groovy 메서드를 사용하면 관리자의 Script Approval이 필요할 수 있습니다.

Declarative Pipeline에서는 `script` 블록 안에서 라이브러리를 불러온 후 `zbomScan`을 호출합니다.

```groovy
pipeline {
    agent any

    stages {
        stage('Z-BOM Scan') {
            steps {
                script {
                    library identifier: 'zbom-lib@main',
                        retriever: modernSCM([
                            $class: 'GitSCMSource',
                            remote: 'https://github.com/ZIEN-TF/z-bom-jenkins-library.git'
                        ])

                    zbomScan(
                        serverUrl: 'Z_BOM_URL',
                        credentialsId: 'Z_BOM_TOKEN',
                        type: 'code',
                        failOn: 'none',
                        webUrl: 'Z_BOM_WEB_URL'
                    )
                }
            }
        }
    }
}
```

비공개 Git 저장소에서 라이브러리를 불러오는 경우 저장소 접근용 Jenkins Credentials를 별도로 지정합니다.

```groovy
library identifier: 'zbom-lib@main',
    retriever: modernSCM([
        $class: 'GitSCMSource',
        remote: 'https://github.com/ZIEN-TF/z-bom-jenkins-library.git',
        credentialsId: 'GITHUB_CREDENTIALS'
    ])
```

여기서 `GITHUB_CREDENTIALS`는 Shared Library 저장소 접근용 Credentials이며, Z-BOM API 인증에 사용하는 `Z_BOM_TOKEN`과는 별개의 값입니다.

폐쇄망 환경에서는 이 저장소를 사내 Git 서버에 미러링한 뒤 `remote` 또는 Project repository 주소만 사내 저장소 주소로 변경합니다.

## 사용 방법

Global Pipeline Library로 등록한 경우 다음과 같이 사용합니다.

```groovy
@Library('zbom-lib') _

pipeline {
    agent any

    stages {
        stage('Z-BOM Scan') {
            steps {
                zbomScan(
                    serverUrl: 'Z_BOM_URL',
                    credentialsId: 'Z_BOM_TOKEN',
                    type: 'code',
                    failOn: 'none',
                    webUrl: 'Z_BOM_WEB_URL'
                )
            }
        }
    }
}
```

`serverUrl`, `credentialsId`, `webUrl`에는 실제 URL이나 토큰을 직접 입력하는 것이 아니라 Jenkins에 등록한 **Credentials ID**를 전달합니다.

## `zbomScan` 인자

| 인자                |    기본값 | 설명                                             |
| ----------------- | -----: | ---------------------------------------------- |
| `serverUrl`       |     없음 | Z-BOM API URL이 저장된 Secret text Credentials ID  |
| `credentialsId`   |     없음 | Z-BOM CI Token이 저장된 Secret text Credentials ID |
| `webUrl`          |     없음 | 보고서 링크용 URL이 저장된 Secret text Credentials ID    |
| `type`            |     없음 | 점검 유형. `code` 또는 `firmware`                    |
| `failOn`          |     없음 | 지정한 심각도 이상의 취약점이 발견되면 빌드를 실패 처리                |
| `timeoutSeconds`  | `1800` | 진단 완료를 기다리는 최대 시간(초)                           |
| `intervalSeconds` |   `10` | 진단 상태를 확인하는 폴링 간격(초)                           |

## `failOn` 설정

`failOn`에는 다음 값을 사용할 수 있습니다.

| 값          | 동작                         |
| ---------- | -------------------------- |
| `none`     | 취약점 심각도와 관계없이 빌드를 실패시키지 않음 |
| `critical` | Critical 취약점이 발견되면 실패      |
| `high`     | High 이상 취약점이 발견되면 실패       |
| `medium`   | Medium 이상 취약점이 발견되면 실패     |
| `low`      | Low 이상 취약점이 발견되면 실패        |

예를 들어 High 또는 Critical 취약점이 있을 때 빌드를 실패시키려면 다음과 같이 설정합니다.

```groovy
zbomScan(
    serverUrl: 'Z_BOM_URL',
    credentialsId: 'Z_BOM_TOKEN',
    type: 'code',
    failOn: 'high',
    webUrl: 'Z_BOM_WEB_URL',
    timeoutSeconds: 1800,
    intervalSeconds: 10
)
```

## 주의 사항

이 라이브러리는 별도의 **Z-BOM 전용 Jenkins 플러그인**을 요구하지 않습니다.

다만 Shared Library를 불러오기 위한 Jenkins Pipeline 및 Pipeline Groovy Libraries 기능과 Git 저장소를 가져오기 위한 Git 관련 플러그인은 Jenkins에 구성되어 있어야 합니다. 일반적인 Jenkins Pipeline 설치 환경에는 이러한 기능이 함께 설치되어 있습니다.