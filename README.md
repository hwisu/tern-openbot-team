# OpenBot Team for Tern

A Tern window plugin that connects agents in the vertical session list. One channel can include a local coordinator and remote workers. There is no separate dashboard. The command labels and routing instructions are in Korean.

## Install and update

Requires Tern Desktop. Tested on 1.0.7 with vertical tabs. Run this on each computer that shows the Tern window.

```sh
tern plugin install github.com/hwisu/tern-openbot-team
tern plugin reload openbot-team
tern plugin list
```

To update an existing **installed copy**, finish in-flight requests first. If replacing a custom plugin with the same ID, back up its folder and move personal configuration out of it before using `--force`.

```sh
tern plugin install github.com/hwisu/tern-openbot-team --force
tern plugin reload openbot-team
```

To match a specific version across computers, clone that tag and install the local directory.

```sh
git clone --branch v2.1.2 --depth 1 https://github.com/hwisu/tern-openbot-team.git
git -C tern-openbot-team rev-parse HEAD
tern plugin install ./tern-openbot-team
```

Compare the commit IDs. Updates reuse Tern's plugin data directory. Installing a version synchronizes code. The optional shared directory below publishes display metadata separately. Each controlling computer keeps its own channel bindings, rules, history and host credentials. Use one controlling window per team. Avoid running multiple coordinators for the same conversation.

## 기존 세션에서 시작하기

1. Tern에서 세로 탭을 켜고 기존 세션을 선택합니다. 에이전트 대화는 이름이 고유한 단독 탭에 둡니다. 일반 셸은 메시지를 받지 않습니다.
2. **⌥⌘Y** 또는 명령 팔레트의 **OpenBot · 현재 채널 설정**에서 **팀원 추가**를 선택합니다. 먼저 추가한 팀원이 조율자가 됩니다. **오케스트레이터**에서 변경할 수 있습니다.
3. **채널 공통 지침 편집**에 팀의 작업 범위와 전달 기준을 작성합니다. 기기별 개인 규칙은 각 작업 폴더에서 별도로 관리합니다.
4. **OpenBot · 오케스트레이터에게 요청**으로 작업을 보냅니다. 조율자는 직접 답하거나 등록한 팀원에게 나누어 맡긴 뒤 대화를 이어서 취합합니다. **팀원에게 메시지 보내기**로 특정 팀원에게만 물어볼 수도 있습니다.
5. **팀원 전환**, **최근 메시지**, **작업 현황**에서 대화로 이동하거나 답을 확인합니다. 취합을 중단해도 이미 실행 중인 에이전트는 중지되지 않습니다.

## 팀 이동과 원격 입력

- **⌥⌘U**로 왼쪽 목록에서 **팀 편집**을 켭니다. 이름을 다른 팀 제목이나 팀원 위로 드래그하고 **완료**를 누릅니다. 기존 호스트 안에서 대화 탭을 대상 세션으로 옮깁니다. 없는 세션은 같은 기기에 만듭니다. 작업 폴더와 대화는 유지됩니다. 소속과 글리프 색상, 다음 배정에 적용되는 채널 지침은 바뀝니다.
- 팀원이 남아 있으면 평소 목록과 팀 편집에서 이름 앞에 ◆로 표시된 조율자를 교체한 뒤 옮기세요. 진행 중인 배정, 작업 중인 탭, 잠긴 세션, 다른 팀과 중복 연결된 탭은 먼저 정리해야 합니다. 두 개 이상의 활성 팀이 필요합니다.
- 원격 단독 채팅에서 모델이 감지되면 아래에 로컬 입력칸이 열립니다. **Enter**로 한 번에 보냅니다. 전송 전 초안은 해당 창의 메모리에만 둡니다. 연결이 끊기면 초안을 확인하고 다시 보내세요. 앱 종료나 플러그인 업데이트 전에 초안을 정리하세요.
- **기본 입력** 또는 **⌥⌘M**으로 원래 입력창으로 전환하면 파일 첨부·여러 줄·슬래시 명령을 사용할 수 있습니다. 일반 SSH 셸과 대화형 터미널의 키 입력은 Tern에서 직접 처리합니다.

## 여러 기기 연결

- [Tern 원격 호스트](https://docs.stencil.so/tern/guide/remote.html)를 사용합니다. 접속받는 기기에 Tern 사용자 서비스가 필요합니다. 권한이 제한된 일반 계정을 권장합니다. 각 클라이언트는 직접 인증해야 합니다.
- **OpenBot · 서버 연결 및 전환**에서 원격 기기를 현재 창에 연결하세요. 해당 기기에 같은 이름의 세션을 열고 그 안에서 에이전트에 로그인합니다. 원래 채널의 **팀원 추가**에서 원격 탭을 명시적으로 선택하세요.
- 같은 이름의 세션은 왼쪽에 한 번만 표시합니다. 탭 옆의 작은 글씨로 기기를 구분합니다. 표시를 합치는 것만으로 메시지가 전달되지는 않습니다. **OpenBot · 호스트 통합 표시 전환**으로 원래 호스트별 메뉴와 드래그 순서를 복원합니다.
- **채널 서버 전환 · 연결 링크**에서 서버로 이동하거나 기본 창을 여는 Tern 링크를 복사합니다. 링크에 호스트 주소가 들어갑니다. 별도 인증이 필요하고 채널 설정은 포함하지 않습니다.
- 주소, 세션, 탭 이름, 작업 폴더가 모두 일치해야 합니다. 중복 탭, 분할 대화, 응답 없는 서버와 작업 중인 탭에는 새 작업을 보내지 않습니다. 재연결 후 요청을 다시 보내세요. 중복 실행을 피하기 위해 자동 재전송하지 않습니다.

### 선택 사항 · 기기 이름과 팀 명단 공유

하나의 관리 기기가 명단을 발행합니다. 각 기기는 동일한 이름, 팀원, 조율자와 글리프를 표시할 수 있습니다. 공유한 명단으로 에이전트 권한이나 실행 대상이 바뀌지 않습니다. 등록하지 않은 주소에는 다른 기기의 이름을 붙이지 않습니다.

1. 접속이 허용된 모든 클라이언트를 신뢰하는 개인 Tern 계정에만 공유를 켭니다. 그 계정에도 이 버전을 설치하고 플러그인 데이터 폴더(`plugin-data/openbot-team`)에 빈 `share-roster` 파일을 만듭니다. 해당 계정에 접속한 클라이언트가 명단을 읽고 갱신할 수 있습니다. 이 파일을 지우면 공유가 중지됩니다.
2. 관리 기기의 같은 데이터 폴더에 있는 `import.json`에 다음 항목을 병합하고 플러그인을 다시 불러옵니다. `registry`에는 Tern에 연결한 정확한 주소를 씁니다. `peers`의 키는 사용자 이름을 뺀 주소이고, 값은 각 기기에 고유한 표시 이름입니다. 관리 기기 자신도 포함합니다.

```json
{
  "registry": "user@server.example",
  "hostLabels": {"local": "Studio"},
  "peers": {"desktop.example": "Studio", "server.example": "Build", "laptop.example": "Mobile"}
}
```

3. 다른 Mac에서는 같은 서버에 인증한 다음 **OpenBot · 팀 명단 동기화**에서 서버와 현재 기기 이름을 선택합니다. **기기별 팀 명단**에서 결과를 봅니다. 발행은 시작할 때와 팀 설정 변경 시에 이뤄지며, 구독 기기는 1분마다 갱신합니다. 수동 동기화도 가능합니다.
4. 공유 범위는 기기 주소와 표시 이름, 활성 팀과 팀원·탭 이름, 조율자, 동시 작업 수, 글리프·색상, 버전 정보입니다. 대화와 초안, 개인 지침, 작업 경로, 인증 정보는 명단에서 제외됩니다. 실제 배정과 역할 설정은 관리 기기에서 진행합니다.

## 표시

- 설정의 **채널 글리프**에서 문자 모양을 바꿉니다. **팀원 관리 → 글리프 색상**에서 색을 바꿉니다. 먼저 등록한 12명은 각자 다른 색을 사용합니다. 같은 표시 이름이 여러 탭에 있으면 고유한 이름을 붙여 주세요.
- **⌥⌘J** 또는 **OpenBot · 실행 내역 접기 전환**으로 **설정 → 에이전트 → 채팅**의 **작업 접기**와 **완료된 작업 접기**를 함께 켜거나 끕니다. 접었을 때는 작업 제목을 눌러 원하는 구간만 펼칠 수 있습니다. 원래 기록과 채팅 답변은 유지합니다.
- CSS 장식은 Tern 1.0.7의 세로 탭 구조에 맞췄습니다. 헤더의 숫자는 탭 수입니다. 탭 추가, 키보드 이동과 드래그는 원래 Tern 세션 단위로 적용됩니다.

## Optional direct delegation

Use the coordinator command for normal operation. For delegation from an existing coordinator chat, enable **리더 탭에서 직접 배정** on that channel and put this instruction in the coordinator's role file, replacing the example names.

> When another team member is needed, end your answer with one plain line in the format below. Wait for the replies before reporting completion.

```text
OPENBOT_TEAM {"channel":"Studio","tasks":[{"to":"Reviewer","task":"Review the agreed scope"}]}
```

Only a configured coordinator can submit this line. Enable this only for a trusted chat. A matching final line can start real work with each recipient's own account, permissions and usage limits. Routed turns include a request ID. Each worker must return the confirmation marker in its prompt. Limit of four delegation rounds, 16 tasks per round and one active request per channel in a window. A reload stops tracking pending work.

## Data and verification

The channel document and roster are included in coordinator requests. Workers receive the channel instructions, their assignment and a reply marker. Reports go back to the coordinator. Keep private data out of shared instructions. No file synchronization, credential transfer or independent network listener is included. Tern stores up to 80 channel messages per channel and 25 recent status entries locally. Clearing those entries leaves native chat transcripts intact. The optional legacy migration reads a trusted local `import.json` from the plugin data directory. Do not install another person's profile export.

Run `python3 tests/run.py` with Tern on PATH. The test uses a disposable Tern instance, a loopback host and deterministic chat blocks. It does not use a model account. It covers native rows, host grouping, delegation, direct messages, result collection, identity checks and reconnect behavior.

Host reachability helpers are from [Aft1n/Switchboard](https://github.com/Aft1n/switchboard/blob/9d59110ea3afa4335ef85469777b79a1e6edfec7/hosts.luau) under the [included MIT license](vendor/Switchboard-LICENSE).
