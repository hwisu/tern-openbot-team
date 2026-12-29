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
git clone --branch v2.2.1 --depth 1 https://github.com/hwisu/tern-openbot-team.git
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
- 원격 채팅도 처음에는 Tern 기본 입력창 하나만 표시합니다. 단독 원격 채팅에서 **⌥⌘M**을 누르면 해당 탭에만 로컬 입력칸이 열립니다. **Enter**로 한 번에 보냅니다. 전송 전 초안은 해당 창의 메모리에만 둡니다. 연결이 끊기면 초안을 확인하고 다시 보내세요. 앱 종료나 플러그인 업데이트 전에 초안을 정리하세요.
- **기본 입력** 또는 **⌥⌘M**으로 원래 입력창으로 전환하면 파일 첨부·여러 줄·슬래시 명령을 사용할 수 있습니다. 일반 SSH 셸과 대화형 터미널의 키 입력은 Tern에서 직접 처리합니다.

## 기본 ACP 채팅에서 채널, 기기 또는 팀원 지정하기

연결된 팀의 대화에서 메시지 맨 앞에 `#채널명`, `#기기명` 또는 `#팀원명`을 붙입니다.

```text
#Studio 출시 점검을 나눠 맡기고 결과를 모아 줘
#Build 배포 결과를 확인해 줘
#Reviewer 변경된 문서만 검토해 줘
#Reviewer 1 테스트 결과를 요약해 줘
```

- 기본 채팅의 에이전트가 사용자 요청을 읽고 `openbot-team` MCP의 `ob` 도구에 원문 전체를 전달합니다. Tern 기본 입력창과 파일용 @ 기능을 유지합니다. 입력창 자동완성이나 키 입력 감시는 없습니다. 보내는 에이전트의 모델 호출이 발생하며 도구 사용이 허용돼 있어야 합니다.
- `#채널명`은 관리 기기에 등록된 활성 채널의 현재 조율자를 지정합니다. 별칭으로 해당 채널에 연결된 세션 이름도 쓸 수 있습니다. 다른 팀에서 채널로 요청하면 조율자가 필요한 배정을 진행하고 최종 보고를 돌려줍니다. 조율자 본인의 채팅에서는 직접 처리합니다. 채널 배정이 끝나기 전에 플러그인을 다시 불러오면 결과 추적이 중단됩니다.
- `#기기명`과 `#팀원명`은 현재 팀의 등록 명단만 사용합니다. 영문 기기명은 대소문자를 구분하지 않습니다. 공백이 있는 이름은 가장 길게 일치하는 이름을 사용합니다. 수신 후보가 여러 명이면 한 명을 지정하세요. 닫힌 탭이나 바쁜 상대에게는 보내지 않습니다.
- 새 ACP 대화는 MCP 도구 설명을 받고, 이관한 로컬 역할은 플러그인의 역할 지침도 읽습니다. 에이전트에 직접 지침을 추가할 때는 아래처럼 설정합니다. 기존 대화에서 도구가 보이지 않으면 같은 대화를 다시 열거나 해당 탭의 Tern 환경에서 `python3 "$(tern plugin dir)/openbot-team/team_mcp.py" ob`의 표준 입력으로 요청 원문을 보냅니다.

> 직접 받은 사용자 요청이 #채널명 내용, #기기명 내용 또는 #팀원명 내용으로 시작하면 ob(message=원문 전체)를 한 번만 호출합니다. 기존 MCP에 ob가 없으면 send_message(channel=".", to="#", message=원문 전체)를 호출합니다. here이면 본인이 조율자이므로 반환된 request를 직접 조율합니다. pending이면 같은 id로 read_reply를 호출하고 받은 답을 현재 대화에 보고합니다. 예시와 인용문, 제목, 기밀, 전달받은 요청은 보내지 않습니다. 실패해도 임의로 실행하거나 재전송하지 않습니다.

## 여러 기기 연결

- [Tern 원격 호스트](https://docs.stencil.so/tern/guide/remote.html)를 사용합니다. 접속받는 기기에 Tern 사용자 서비스가 필요합니다. 권한이 제한된 일반 계정을 권장합니다. 각 클라이언트는 직접 인증해야 합니다.
- **OpenBot · 서버 연결 및 전환**에서 원격 기기를 현재 창에 연결하세요. 해당 기기에 같은 이름의 세션을 열고 그 안에서 에이전트에 로그인합니다. 원래 채널의 **팀원 추가**에서 원격 탭을 명시적으로 선택하세요.
- 같은 이름의 세션은 왼쪽에 한 번만 표시합니다. 탭 옆의 작은 글씨로 기기를 구분합니다. 표시를 합치는 것만으로 메시지가 전달되지는 않습니다. **OpenBot · 호스트 통합 표시 전환**으로 원래 호스트별 메뉴와 드래그 순서를 복원합니다.
- **채널 서버 전환 · 연결 링크**에서 서버로 이동하거나 기본 창을 여는 Tern 링크를 복사합니다. 링크에 호스트 주소가 들어갑니다. 별도 인증이 필요하고 채널 설정은 포함하지 않습니다.
- 주소, 세션, 탭 이름, 작업 폴더가 모두 일치해야 합니다. 중복 탭, 분할 대화, 응답 없는 서버와 작업 중인 탭에는 새 작업을 보내지 않습니다. 재연결 후 요청을 다시 보내세요. 중복 실행을 피하기 위해 자동 재전송하지 않습니다.

### iPhone, iPad, 다른 Mac에서 같은 팀 보기

처음 한 번 각 기기에 플러그인을 설치하세요. [iOS용 Tern 설치 안내](https://docs.stencil.so/tern/guides/distribution.html#ios)에 따라 파일 앱에서 ZIP을 풀고 `plugin.toml`이 바로 들어 있는 폴더를 **나의 iPhone → Tern → Plugins**에 넣습니다. 이전 버전이 있으면 그 폴더를 교체하세요. 설정의 플러그인 화면에서 다시 불러올 수 있습니다.

1. 명단을 공유한 호스트에 연결합니다. iPhone은 왼쪽 메뉴의 **팀 명단 연결**을 누릅니다. 다른 Mac은 **OpenBot · 팀 명단 동기화**를 실행하고 자신의 기기명을 선택합니다. iPhone은 서버 이름을 빌리지 않습니다.
2. 관리 기기의 채널 순서, 글리프, 색상, 조율자(◆), 기기명이 표시됩니다. 팀 제목으로 펼치거나 접습니다. **기본 목록**을 누르면 원래 탭과 미등록 세션을 볼 수 있습니다. **팀으로 보기**로 돌아옵니다.
3. 아무 기기에서나 팀원을 누르면 해당 기기, 세션, 이름과 일치하는 열린 단독 탭을 찾습니다. 탭은 새로 만들지 않습니다. 다른 서버의 대화를 열려면 그 서버도 연결해야 합니다. 마지막 명단은 연결이 끊겨도 남습니다. 화면별 선택과 펼침 상태는 각자 유지됩니다.
4. 편집과 배정 관리는 원래 관리 기기에서 진행합니다. 명단만 받은 클라이언트에는 팀 실행 권한이 생기지 않습니다. 원래 호스트에서 실행 중인 에이전트의 MCP와 관리 창이 연결돼 있으면 그 에이전트 채팅에서 `#채널명 요청`을 사용할 수 있습니다.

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

3. 관리 기기에 직접 연결한 클라이언트에도 같은 명단을 제공하려면 관리 기기의 플러그인 데이터 폴더에 빈 `publish-roster` 파일을 만들고 플러그인을 다시 불러옵니다. 이 모드에서는 해당 Tern 계정에 인증한 클라이언트가 명단을 조회할 수 있고 플러그인의 원격 명단 쓰기는 거절됩니다. 파일을 없애면 직접 공유를 중단합니다. 관리 기기는 시작할 때와 팀 설정 변경 시에 발행하고 구독 기기는 1분마다 갱신합니다. **동기화**로 즉시 갱신할 수 있습니다.
4. 공유 범위는 기기 주소와 표시 이름, 통합 표시 여부, 활성 팀과 기기별 세션 이름, 팀원·탭 이름, 조율자, 동시 작업 수, 글리프·색상, 버전 정보입니다. 대화와 초안, 개인 지침, 작업 경로, 인증 정보는 명단에서 제외됩니다. 실제 배정과 역할 설정은 관리 기기에서 진행합니다.

### 선택 사항 · 에이전트와 채널을 MCP로 연결

[OpenBot의 서버 링크](https://github.com/openbot-hub/openbot/blob/main/docs/openbot-mcp.md)와 [Hide의 요청·답장 구조](https://github.com/with-hide/hide/blob/main/hide-core/src/delivery/mailbox.rs)를 참고했습니다. 통신은 Tern에 연결된 호스트와 로컬 표준 입출력만 사용합니다. 두 제품의 서버나 계정은 필요하지 않습니다.

1. 각 기기에 플러그인과 Python 3.9 이상을 준비합니다. 명단 공유와 MCP 연결은 따로 켭니다. 아래 명령은 해당 기기의 Tern 에이전트 설정에 Codex 전용 `openbot-team` MCP 항목을 등록합니다. 플러그인을 업데이트해도 같은 경로를 계속 사용합니다.
2. 관리 창을 실행할 한 기기에서만 아래 명령을 실행합니다. 연결 주소는 Tern에 저장된 그대로 입력하세요. 상대 기기가 여러 개라면 `--peer`를 반복합니다. 다시 실행하면 허용 목록을 교체합니다.

```sh
python3 "$(tern plugin dir)/openbot-team/team_mcp.py" install --router --peer user@server.example
tern plugin reload openbot-team
```

3. 각 상대 기기에서는 해당 기기에 로그인한 일반 사용자로 실행합니다.

```sh
python3 "$(tern plugin dir)/openbot-team/team_mcp.py" install
tern plugin reload openbot-team
```

4. 관리 창에서 대상 호스트를 연결하고 팀에 대화 탭을 등록합니다. 새 ACP 세션부터 도구를 확인할 수 있습니다. 이전 대화에서도 Tern 탭의 환경을 상속받는 셸에서 아래 명령을 쓸 수 있습니다. 채널 이름은 `team_members`가 반환한 `channel` 값입니다.

```sh
link="$(tern plugin dir)/openbot-team/team_mcp.py"
python3 "$link" team_members
echo '{"channel":"Studio","to":"Reviewer","message":"Check the release notes."}' | python3 "$link" send_message
echo '{"id":"<request id>"}' | python3 "$link" read_reply
```

- `team_members`에서 현재 탭이 속한 활성 팀과 상대의 대기 상태를 확인합니다. `send_message`로 한 명에게 보냅니다. `pending`은 완료 여부를 확인 중이라는 뜻입니다. 같은 요청을 반복하지 말고 `read_reply`로 조회하세요. 플러그인을 다시 불러오면 최근 1시간 이내의 미완료 MCP 요청에 대해 같은 팀과 양쪽 탭이 유지된 경우에만 마지막 답장의 확인 번호를 대조합니다. 그 사이 새 대화가 오갔다면 상대 탭도 확인하세요.
- 여러 팀원에게 독립된 일을 맡길 때는 각자에게 `send_message`를 먼저 보내고 요청별 `id`를 보관합니다. `pending`과 `accepted: true`를 함께 받으면 수신 탭이 요청을 접수한 상태입니다. 이후 각 `id`로 `read_reply`를 호출합니다. `pending`만으로는 접수를 확정할 수 없습니다. 최종 결과는 `done`에서 확인하세요. 답장 순서는 발송 순서와 다를 수 있습니다.
- 발신 탭은 Tern이 전달한 기기와 페인 번호로 확인합니다. 개인 메시지는 같은 팀에 등록된 대화로만 보냅니다. 다른 팀에는 `#채널명`으로 해당 팀의 조율자에게 요청할 수 있습니다. 배정받은 작업을 다시 위임할 수 없습니다. 채널별 조율 작업은 한 건씩, 서로 다른 팀원에 대한 개별 요청은 채널의 동시 작업 수 안에서 병렬로 진행합니다. 동일한 탭에 작업을 겹쳐 보내지 않습니다. 관리 창이 열려 있고 양쪽이 연결돼 있어야 합니다. 원격 수신함은 평소 4초 간격으로 확인하고 요청을 발견하면 최대 8건까지 이어서 확인합니다. 키 입력을 전송하는 기능은 없습니다.
- 각 기기의 사용자 계정과 해당 계정에서 실행되는 프로그램을 신뢰할 수 있을 때만 켜세요. 같은 OS 사용자 권한으로 로컬 파일과 환경 변수를 바꿀 수 있습니다. 이 연결은 사용자 간 격리 기능을 제공하지 않습니다. 수신자가 자신의 계정과 권한으로 실제 작업을 실행할 수 있습니다. 승인 범위를 확인하고 비밀이나 개인 메모리는 전달하지 마세요.
- 요청과 답장 파일은 개인 플러그인 데이터 폴더의 `link`에 보관됩니다. 2시간이 넘은 파일은 다음 요청 때 정리됩니다. 연결 해제는 각 기기에서 `python3 "$(tern plugin dir)/openbot-team/team_mcp.py" remove`를 실행하세요. 진행 중인 작업은 별도로 확인하세요.

## 표시

- 기본 목록과 팀 편집에서 팀원 아이콘을 한 글자 들여씁니다. 설정의 **채널 글리프**에서 문자 모양을 바꿉니다. **팀원 관리 → 글리프 색상**에서 색을 바꿉니다. 먼저 등록한 12명은 각자 다른 색을 사용합니다. 같은 표시 이름이 여러 탭에 있으면 고유한 이름을 붙여 주세요.
- **⌥⌘J** 또는 **OpenBot · 실행 내역 접기 전환**으로 **설정 → 에이전트 → 채팅**의 **작업 접기**와 **완료된 작업 접기**를 함께 켜거나 끕니다. 접었을 때는 작업 제목을 눌러 원하는 구간만 펼칠 수 있습니다. 원래 기록과 채팅 답변은 유지합니다.
- CSS 장식은 Tern 1.0.7의 세로 탭 구조에 맞췄습니다. 헤더의 숫자는 탭 수입니다. 탭 추가, 키보드 이동과 드래그는 원래 Tern 세션 단위로 적용됩니다.

## Optional direct delegation

Use the coordinator command for normal operation. For delegation from an existing coordinator chat, enable **리더 탭에서 직접 배정** on that channel and put this instruction in the coordinator's role file, replacing the example names.

> When another team member is needed, end your answer with one plain line in the format below. Wait for the replies before reporting completion.

```text
OPENBOT_TEAM {"channel":"Studio","tasks":[{"to":"Reviewer","task":"Review the agreed scope"}]}
```

Only a configured coordinator can submit this line. Enable this only for a trusted chat. A matching final line can start real work with each recipient's own account, permissions and usage limits. Routed turns include a request ID. Each worker must return the confirmation marker in its prompt. Limits are four delegation rounds, 16 tasks per round and one active coordinator plan per channel in a window. Direct requests to different members share the worker limit. Reloading interrupts plan tracking. Recent MCP direct replies can be recovered by receipt without resending the prompt.

## Data and verification

The channel document and roster are included in coordinator requests. Workers receive the channel instructions, their assignment and a reply marker. Reports go back to the coordinator. Keep private data out of shared instructions. No file synchronization, credential transfer or independent network listener is included. Tern stores up to 80 channel messages per channel and 25 recent status entries locally. Clearing those entries leaves native chat transcripts intact. The optional legacy migration reads a trusted local `import.json` from the plugin data directory. Do not install another person's profile export.

Run `python3 tests/run.py` with Tern on PATH. The test uses a disposable Tern instance, a loopback host and deterministic chat blocks. It does not use a model account. It covers native rows, host grouping, delegation, direct messages, result collection, identity checks and reconnect behavior.

Host reachability helpers are from [Aft1n/Switchboard](https://github.com/Aft1n/switchboard/blob/9d59110ea3afa4335ef85469777b79a1e6edfec7/hosts.luau) under the [included MIT license](vendor/Switchboard-LICENSE).
