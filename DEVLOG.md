# 개발일지 (DEVLOG)

여러 세션·계정이 같은 서버와 저장소를 다룹니다. **누가 무엇을 하고 있는지 여기서 확인하고, 작업을 마치면 여기에 남깁니다.**

**쓰는 법**
1. 작업을 **시작할 때** "현재 상황"을 읽는다. 다른 세션이 맡은 일은 건드리기 전에 사용자에게 묻는다.
2. 작업을 **마칠 때**(또는 중간에 큰 단계가 끝날 때)
   - "현재 상황"을 지금 상태로 **고쳐 쓴다** (지난 내용은 지운다)
   - "기록" 맨 위에 오늘 항목을 **추가한다** (지난 기록은 지우지 않는다)
3. 비밀값(비밀번호·토큰·키·웹훅 주소·IP)은 쓰지 않는다. 이 저장소는 공개다.
4. 커밋: `docs: 개발일지 — 한 줄 요약`

---

## 현재 상황 (2026-12-16 기준)


### 진행 중인 세션

| 세션 | 어디서 | 맡은 일 | 상태 |
|---|---|---|---|
| 서버 세션 | `homelab` · `/home/dg/hub/src` (Remote Control, tmux `claude`) | 서버 OS·보안·백업, 프로젝트 배포 | 백업 완료 · 제자리 공개 · 라이프코치 공개 · Dativus 축소판 공개 · **관리 화면 3차까지 공개**(`admin.donggyun.app`, Access — 그래프·버튼·브라우저 터미널) · OS 업데이트 완료 |
| WMS 담당 세션 | 클라우드 세션 (다른 계정) | `deploy/wms`, Project01 `web` 브랜치 | 웹 기능 보강(`f1885e3`) + 데모 데이터 보정 **서버 반영·확인 완료** (2026-12-12) → [`deploy/wms/HANDOFF.md`](deploy/wms/HANDOFF.md) |
| 클라우드 세션 (디자인·점검) | claude.ai 클라우드 | 사이트 디자인, 서버 점검·백업 스크립트 작성 | 오늘 작업 마침. 포트폴리오 작업 때 다시 씀 |

### Dativus 로컬 LLM 개선 — 이어서 할 곳 (2026-12-24 확인)

- 계획서 `docs/local-llm-plan-2026-12.md`(Dativus 저장소) 항목 **모두 끝·반영**(서버 세션 마지막 `aea342a`). 결과는 `docs/local-llm-baseline-2026-12-19.md`
- 그 뒤 클라우드 세션이 PR #55~#64를 올려 병합·반영됨(12-21 `833609a`): 비교 근거 다듬기, 기술 질문 웹 근거, 속도. #55: 코드 실행 확인에 빠져나갈 길이 있어(`re.enum.sys.modules['os']`) 껐다가, **12/24 샌드박스 컨테이너 `dativus-sandbox-1`에서만 돌리게 바꿔 다시 켬**(끄려면 `CODE_CHECK=off`)
- 작업 폴더: 개발 클론 `/home/dg/hub/dati-voice-src`(브랜치에서 작업 → push), 배포 폴더 `/home/dg/hub/dativus`는 건드리지 않음(main에 병합하면 `dati-auto-update.timer`가 5분 안에 반영)
- 규칙: **main 병합 = 자동 배포라 매번 사용자에게 묻는다.** 유료 API·외부 LLM 안 씀(개인 모드 `LOCAL_ONLY=on`, qwen2.5:3b). 운영 컨테이너에서 평가를 돌릴 땐 `/tmp/dv`에 복사해 돌리고 끝나면 지운다
- 평가: `docker exec -w /tmp/dv dativus-fastapi-1 python -m evalset.run full --repeats 1 --stream` (63문항 약 20분). 테스트는 fastapi 이미지로 `pytest tests --ignore=tests/test_graphrag_e2e.py`(513개)
- 계획서의 "화면 문제" 7개는 12/19에 이미 끝나 있었음. 12/24에 기능 안내·할 일·브리핑 반영(배포 `d3032a1`)
- 12/24에 ERD·샌드박스·나만의 도우미·학습 자료 고르기·할 일 합치기 반영(배포 `079874e`). 다음: **⓪ 데이터 엔지니어링 동료(선생님 아님 — 사용자가 방향을 바꿈: 프로젝트를 만들 때 "이렇게 하면 여기서 문제가 생긴다"고 짚어 주기). ERD 봐주기(`8811fa7`)·SQL 봐주기(`53199d8`) 반영됨. 데이터 흐름 봐주기(`ecc4834`) 반영됨. 설정 봐주기 + 성능 시험에서 나온 것 고침 + SQL 짜기가 브랜치 `feat/sql-selfcheck`(`f5a8a11`, `feat/config-review` 포함)에 됨, **병합 승인 대기**. 그다음 "왜 그런가"를 더 물을 때 쓸 노트. 계획서 `docs/de-mentor-plan-2026-12.md`** ① **사용자 PC에서 데스크톱 Dati 0.3.0 빌드·올리기** (할 일 합치기는 새 버전부터. 지금 나가 있는 것은 0.2.3) ② LoRA 학습 도구는 반영됨(`7bdebbf`). **실용성 판단(12/24): 지금은 미룸** — 틀리는 문항 5종 중 LoRA로 고칠 만한 것은 1종(m-rec-03), 말투·형식은 지시문(도우미)만으로 75→100%. 다시 볼 때: 고른 자료 200개 + 지시문으로 안 되는 말투가 있을 때. 지능은 더 큰 모델(PC의 RTX 3060에서 돌리기)이 답 ②-1 외국어 고침 지시문이 답에 새던 것은 고침(`8811fa7`) ③ 라우팅 holdout h-cod-03, 들쭉날쭉한 m-rec-03·c-ctx-02

### 서버에 지금 떠 있는 것

- 사이트 `donggyun.app` · 스펙 오디세이 `spec.donggyun.app` · WMS 데모 `wms.donggyun.app` (`f1885e3`, 매일 04:00 데모 DB 초기화)
- 제자리 `deploy/jejari` (2026-12-12): app·caddy·oracle·mongo·redis·kafka, `127.0.0.1:8084` → **`jejari.donggyun.app` 공개(2026-12-12)**. 실제 시간표(README ⑤) 남음 → [`deploy/jejari/README.md`](deploy/jejari/README.md)
- 라이프코치 `deploy/life-coach` (2026-12-12): web(caddy)·api(FastAPI)·db(PostgreSQL), `127.0.0.1:8085`. 소스는 Life-Coach main(`71f2ffd`, 인증 수정 PR #6 병합 2026-12-13) — main 병합 시 5분 안에 자동 반영. **`lifecoach.donggyun.app` 공개(2026-12-12)**, 백업 적용됨 → [`deploy/life-coach/README.md`](deploy/life-coach/README.md)
- Dativus 축소판 `deploy/dativus` (2026-12-13): 오라클 가입이 막혀 homelab에 줄여서 올림. frontend·spring·fastapi·db·neo4j·ollama(qwen2.5:3b) + Brain_Data kafka·clickhouse. `127.0.0.1:8086` → **`dativus.donggyun.app` 공개(2026-12-13)**, Groq 키 넣음. 소스 `/home/dg/hub/dativus`(`docs/server-deploy`)·`/home/dg/hub/brain_data` — 공개 저장소라 서버에서 push 안 함 → [`deploy/dativus/README.md`](deploy/dativus/README.md)
- 관리 화면 `deploy/admin` (2026-12-13): `127.0.0.1:8087`, 서버 지표·프로젝트·로그·작업 기록 + 2차 버튼(업데이트·켜기·끄기·재시작) + **3차 브라우저 터미널 `/term`**(ttyd, 유닉스 소켓, tmux `web`, dg cron `term.sh` 매분 유지). 앱이 Cloudflare Access JWT를 검사 — **`admin.donggyun.app` 연결(2026-12-13), Cloudflare Access(본인 이메일만)**. 수집기 dg crontab 2분마다 → [`deploy/admin/README.md`](deploy/admin/README.md)
- Grafana · Prometheus · node_exporter (서버 안에서만)
- 백업 `homelab-backup.timer` 매일 03:30 → 서버 안 7일 + Cloudflare R2 `homelab-backup` 버킷 (restic 암호화). 실패하면 디스코드 알림
- tmux 세션 `claude` = Remote Control(서버 세션). 2026-12-12 확인: `ops`는 없음
- code-server (VS Code) `127.0.0.1:8080` (+26089 보조), `dg`로 실행

### 남은 할 일 (우선순위)

자세한 목록과 방법은 [`CLAUDE.md`](CLAUDE.md)의 "남은 할 일".

1. ~~백업 설치~~ ✅ 2026-12-12
2. **제자리 실제 시간표** (사용자, 집에서): `.env`에 공공데이터 키 → `sudo bash deploy/jejari/install.sh` → 첫 시간표 갱신. 그 전엔 오늘·내일 검색에 열차 없음 (터널 연결은 2026-12-12 완료)
3. ~~제자리 DB 백업 적용~~ ✅ 2026-12-12 15:07 (MySQL·Oracle·MongoDB → R2)
4. ~~보안 업데이트 적용~~ ✅ 2026-12-13 (19개, 재부팅 불필요) · SSH 다듬기
5. 라이프코치 (사용자, 집에서): ① `sudo bash infra/backup/install.sh` 한 번 더 (restic 정리 수정 적용) ~~② main 합치기~~ ✅ ③ 안드로이드 앱 다시 빌드(서버 주소만, 토큰 칸 없어짐)·폰에서 전송 확인 ④ (선택) `GOOGLE_API_KEY`로 알약 분석
6. 데스크톱(브라우저로 쓰는 Ubuntu): 쓸 때만 켜는 방식, 상한 2.5GB — 프로젝트 배포 뒤 실제 메모리 보고
7. 포트폴리오: 제자리 상세 페이지, 사이트 `백업` 카드 갱신
8. Dativus (사용자): 브라우저로 가입·로그인·대화 확인 · `/etc/homelab/backup.env`에 Dativus DB·`.env` 추가 후 `sudo homelab-backup`으로 확인
9. ~~관리 화면 3차: 브라우저 터미널~~ ✅ 2026-12-13 · 데스크톱은 메모리 여유(약 5GB) 때문에 보류 · ~~사이트 링크~~ ✅
10. 자동 반영: 스펙 오디세이 ✅(dg cron `infra/auto-update`) · Dativus 타이머 ✅ (2026-12-13 21:40 설치, 5분마다 정상) · **Brain_Data도 같은 타이머 ✅ (2026-12-15)** · 라이프코치 ✅ (PR #6 병합 후 서버를 main으로) · WMS는 담당 세션에 묻기
11. 스펙 오디세이 `GROQ_API_KEY` (AI 기능 꺼져 있음) · ufw, cloudflared 지표 포트 등 (선택)

### 메모리 재배치 (2026-12-14) — 제자리 깨우기 방식 ✅

사이트·데모는 사용자 본인만 씀 → 데모는 필요할 때만 켜고 메모리를 Dativus에. 자세히: [`deploy/wake/README.md`](deploy/wake/README.md)
- **남은 메모리** (`free`의 available): 제자리 깨어 있음 **5.2GB** → 잠듦 **8.7GB** (**약 3.5GB 확보**). 스왑 1.8GB → 1.2GB
- 24시간: Dativus · 라이프코치 · 사이트·관리 화면·모니터링 / 깨우기: 제자리 (다음 후보: 스펙 오디세이 약 0.6GB, WMS는 담당 세션에 묻기)
- 관리 화면 메모리 경고 ✅ (여유 2GB 아래 주의 · 1GB 아래 위험 · 7일 최저 여유 표시 — 2026-12-14 기준 7일 최저 4.5GB)
- zram ✅ 2026-12-14 사용자 설치: `/dev/zram0` 3.6GB zstd 우선순위 100 + `/swap.img` 4GB(-1), swappiness 100
- 다음 후보: 스펙 오디세이 깨우기, ollama 평소 끄기 → 최종적으로 Dativus 이사(RAM 교체형 장비)

### 프로젝트 배치 (2026-12-12 결정)

| 어디 | 무엇 | 이유 |
|---|---|---|
| homelab | 사이트, 스펙 오디세이, WMS, **제자리**, Life Coach(보안 수정 후), 데스크톱(쓸 때만) | 완성된 데모를 안정적으로 보여 주는 곳 |
| homelab (임시, 2026-12-13) → 새 서버 또는 오라클 | **Dativus + 로컬 LLM** (축소판, qwen2.5:3b) | 계속 커지는 프로젝트. DB 미완성 → 서버 먼저 확보해 개발용으로 쓰다가 공개 |
| Cloudflare Pages | Merge Conflict (`game.donggyun.app`) | 정적 게임, 이미 배포됨 |

### 확인이 필요한 것

- [x] WMS 새 버전 반영 (`f1885e3`, 데모 DB 새로 만듦) — 2026-12-12 사용자 확인
- [x] WMS 데모 `admin` / `1234` 로그인 — 2026-12-12 사용자 확인
- [x] WMS 매일 04:00 초기화 cron — 2026-12-12 `dg` crontab에 등록 확인
- [ ] 서버 로그인 알림·Grafana 경보(디스코드)가 어디에 설정돼 있는지 문서로 남기기
- [ ] 백업 비밀번호·R2 키를 디스코드 임시 보관 → 비밀번호 관리자로 옮기기 (사용자)
- [ ] Cloudflare 사용자 API 토큰 `Edit Cloudflare Workers`(모든 버킷 관리자 권한)가 아직 필요한지
- [ ] 사이트 타임라인의 Dativus 기간(지금은 "2026"만), 연락처 공개 여부
- [ ] GitHub에 남은 `redesign-calm` 브랜치 지울지 (이미 `main`에 합쳐짐)

---

## 기록 (최신이 위)

### 2026-12-24 밤(10) · 서버 세션 — 성능 시험에서 나온 것 고치기, SQL 짜기 (브랜치 `feat/sql-selfcheck`, 병합 전)

- 봐주기가 놓친 것 채움: 동시 대여·음수·한 칸에 여러 값·코드 중복·재고 덮어쓰기·월말 하루·동명이인. 실제 DB 3개와 SQL 560여 개에서 오진 안 늚. ` .env` 띄어쓰기, `movies`를 `movy`로 읽던 것도 고침
- SQL 짜기: 처음엔 모델이 쓴 SQL을 고치는 방식이었는데 7/24 → 8/24로 효과 없음. **모델은 "무엇을 무엇별로"만 고르고 코드가 SQL을 조립**하게 바꿈(`sql_plan.py`), 가짜 자료로 돌려 보고 냄(`sql_writer.py`)
- 점수(정답 SQL과 결과 비교, `python -m evalset.sql_check`): 보면서 고친 24문항과, 만들기 전에 봉한 16문항. 봉한 문항 첫 시도 모델 6/16 → 새 방식 15/16

### 2026-12-24 밤(9) · 서버 세션 — Dativus 성능 시험: 캡스톤 하나를 실제로 만들어 채점

- `/home/dg/hub/capstone-bike`(서버에만, 저장소 아님, 지금은 꺼 둠, `127.0.0.1:18900`): 공유 자전거. PostgreSQL+outbox → Kafka → ClickHouse → 현황 화면. 채점·기록은 그 폴더 README
- 봐주기: 미리 적은 정답 44개 중 39개(89%), 멀쩡한 SQL 2개 오진 없음. **만들기는 약함**: 모델이 짠 SQL은 횟수·금액이 틀리고 Kafka 컨슈머 코드는 못 쓰는 수준, 지식 답도 틀림
- 고칠 것(아직 안 함): ERD 놓친 것 4개(동시 대여·음수·여러 값 한 칸·코드 중복), SQL `재고칸 = ?`(`_available` 이름), 스스로 짠 SQL의 `< '12-31'`, 답에서 ` .env` 앞 공백이 사라짐, 모델이 짠 SQL을 자동으로 봐주기

### 2026-12-24 밤(8) · 서버 세션 — 데이터 흐름 봐주기 반영(`ecc4834`), 설정 봐주기 (브랜치 `feat/config-review`, 병합 전)

- docker-compose·Kafka 설정·ClickHouse 테이블을 붙여 넣으면 약 50가지 규칙으로 짚음. 모델 없음. **붙여 넣은 비밀값은 답·캔버스·서버 로그에 안 나옴**(시험함)
- ClickHouse 테이블을 일반 DB로 보고 "기본 키가 없다"고 하던 오진도 해결
- 찾은 것(**아직 안 고침, 사용자에게 물을 것**): 제자리 `compose.yaml`의 Kafka가 볼륨이 아니라 `/tmp/kafka-logs`에 저장 → 컨테이너를 다시 만들면 토픽이 사라짐(`KAFKA_LOG_DIRS: /var/lib/kafka/data` 한 줄이면 됨. 같은 이미지로 확인). 제자리는 팀 저장소라 고치려면 우리 덧붙임 파일(`deploy/jejari/compose.homelab.yaml`)에
- 테스트 1039 + 화면 30 통과, 임시 서버·브라우저 확인, 라우팅 전과 같음

### 2026-12-24 밤(7) · 서버 세션 — SQL 봐주기 반영(`53199d8`), 데이터 흐름 봐주기 (브랜치 `feat/flow-review`, 병합 전)

- "주문을 Kafka로 받아서 ClickHouse에 넣을 거야. 문제 없을까?"처럼 말하면 단계를 읽어 캔버스에 그리고, 말에 없던 것(중복·순서·늦은 자료·재처리·감시 등 약 28가지)을 짚음. 모델 없음
- "중복은 event_id로 막을게"처럼 이어 말하면 앞의 설계와 합쳐 다시 봄. 하루 건수를 말하면 도구가 지나치게 큰지도 봄
- 테스트 980 + 화면 30 통과, 임시 서버·브라우저 확인, 라우팅 100%·holdout 96.7%(전과 같음)

### 2026-12-24 밤(6) · 서버 세션 — ERD 봐주기 반영(`8811fa7`), SQL 봐주기 (브랜치 `feat/sql-review`, 병합 전)

- SQL을 붙여 넣고 "이거 맞아?", "왜 느려?"라고 하면 틀린 합계·빠지는 날짜·느린 조건·위험한 변경을 약 35가지 규칙으로 짚음. 모델 없이 코드로(라이브러리 `sqlglot` 추가, 배포 때 자동 설치)
- 앞 대화에서 준 CREATE TABLE도 이어서 씀(화면이 `table_sql`로 따로 보냄 — 대화 기록은 메시지당 400자로 잘리기 때문)
- 실제 프로젝트 SQL 567개로 오진 확인. 임시 서버로 끝까지 확인(답 0.5초 안팎), 테스트 934 + 화면 29 통과, 라우팅 100%·holdout 96.7%(전과 같음)
- Dativus에서 찾은 것(**아직 안 고침**): `training_store.py`·`draft_store.py`의 `user_id::text = …`는 인덱스를 못 씀

### 2026-12-24 밤(5) · 서버 세션 — Dativus ERD 봐주기 (브랜치 `feat/erd-review`, 병합 전)

- 방향 변경: 가르치는 선생님보다 **설계를 같이 보는 동료**가 먼저. 계획서 순서를 다시 씀
- ERD(SQL)를 붙여 넣고 "봐줘"라고 하면 문제 21가지를 코드로 찾아 언제 문제가 되는지·고치는 SQL·이유를 말함. 캔버스에도 표시. 말로 부탁한 초안은 흔한 문제를 미리 고쳐서 냄
- 실제 설계로 시험: 제자리 40개 표 → 1건, 라이프코치 12개 → 1건, Dativus 14개 → 12건(`session_agents` 기본 키 없음, `workspace_members` 중복 가능, `user_id` 타입 불일치 — **아직 안 고침, 사용자에게 물을 것**)
- 실제 모델로 돌려 찾은 버그: 예약 초안이 (의사, 날짜)를 묶어 하루 한 건만 받게 됐음 → 고침
- 외국어 고침 지시문이 답에 새던 것 고침. 데이터 엔지니어링 시험지 60문항 추가, 지금 점수 **8.3%**(1회, 배포본 기준)
- 테스트 861 통과. 화면은 가짜 서버로 확인(실제 배포 화면은 병합 뒤 확인)

### 2026-12-24 밤(4) · 서버 세션 — Dati를 데이터 엔지니어링 선생님으로: 계획서

- 지금 답을 12문항으로 재 봄: 쓸 만함 2, 얕음 2, 틀리거나 엉뚱함 8 (SCD Type 2를 공항 안전 규정이라고 함). 그래서 검증한 노트로만 답하고 채점·검사는 코드가 하는 계획으로 씀
- 다섯 기둥: 노트 · 조수(SQL·ERD·Kafka 계산) · 실습장 · 선생님(진단·복습·면접) · 내 프로젝트(Brain_Data ADR 26개). LoRA는 구조만 둠
- 아직 만든 것 없음. 사용자가 정할 것 세 가지는 계획서 6장

### 2026-12-24 밤(3) · 서버 세션 — Dativus LoRA 학습 도구 (`7bdebbf`)

- **Ollama 0.40.22는 LoRA 붙이기(`ADAPTER`)와 양자화를 뺐음**(임시 컨테이너에서 확인). 그래서 원래 모델 파일의 복사본에 LoRA를 직접 합치는 `lora/merge.py`를 만듦. 1.9 → 2.1GB, 속도 10%쯤 느려짐, 합치는 데 23초
- PC: `lora/setup.ps1`·`train.ps1`. 서버: `lora/server.sh add/test/on/off`. 평가를 통과해야 켜지고, 언제든 원래 모델로 돌아감
- 작은 모델(0.5B)을 CPU로 진짜 학습시켜 끝까지 확인: 배운 말투가 합친 모델에서도 나옴. 3B는 합치기·시험·켜기·끄기까지만 확인. **RTX 3060에서 돌려 본 것은 아님**
- 테스트 750개 통과. 운영 Ollama·AI 서버는 건드리지 않음 (임시 컨테이너·이미지·볼륨은 모두 지움)
- 배포 뒤 전체 평가 63문항 2번: 통과 92.9%(92.1~93.7), 형식 100%, 라우팅 100%, 첫 글자 0.59초, 답 3.6초(중앙값). 쓰기 15.5토큰/초, 시간의 85%가 쓰는 시간
- 스왑이 가득 참(7.6GB). 쉬는 중인 `dati-voice`가 2.7GB로 가장 큼. CPU는 7일 평균 4%, 남은 메모리 7GB라 급하지 않음

### 2026-12-24 밤(2) · 서버 세션 — Dativus 데스크톱과 웹 할 일 합치기 (`079874e`)

- 데스크톱 Dati와 웹의 할 일이 한 목록이 됨. 데스크톱이 켜져 있으면 웹을 닫아 둬도 알림이 울리고, 웹이 같은 것을 또 울리지 않음. 끊겨도 PC에서는 계속 쓰고 이어지면 맞춤
- 서버로 가는 것은 글과 시각뿐. 보던 창의 제목·주소는 PC에만 둠
- 서버 쪽은 배포 끝. **데스크톱은 사용자 PC에서 새 버전(0.3.0)을 빌드해 올려야 적용됨**
- 데스크톱 테스트 78개, 서버 734개 통과. 데스크톱 동기화 코드를 실제 서버 코드에 붙여 확인, Rust는 윈도우용 `cargo check`까지. 윈도우에서 앱을 띄워 본 것은 아님

### 2026-12-24 밤 · 서버 세션 — Dativus 학습 자료 고르기 화면 (`7b017af`)

- `/training`(채팅 왼쪽 아래 "학습 자료 고르기"): 개인 공간의 질문·답을 하나씩 보고 넣기·고치기·빼기, 직접 쓰기, JSONL로 받기. **사람이 고른 것만** 쓰임
- 이메일·전화번호·비밀번호·키·계좌처럼 보이면 막음(이름·사정은 코드가 못 알아봄). 활동 기록·할 일·팀 대화·코드가 쓴 답은 후보에서 뺌
- 새 표 `assistant_training` (Dativus PostgreSQL). 뺀 것은 내용 없이 표시만 남김
- 테스트 733개·화면 25개 통과, 시험용 DB로 처음부터 끝까지 확인. 답을 만드는 길은 안 바꿔서 전체 평가는 안 돌림

### 2026-12-24 저녁 · 서버 세션 — Dativus 나만의 도우미 (초안 → 시험 → 켜기, 배포 `afcaebc`)

- "회의록 정리 도우미 만들어줘"라고 하거나 비슷한 질문이 되풀이되면 Dativus가 도우미를 만들어 시험하고, 통과한 것만 왼쪽 "커스텀 에이전트" 칸에서 권함. **사용자가 켜기를 눌러야 쓰임**
- 처음에는 3B 모델에게 설계를 맡겼는데 여섯 개 모두 쓸 수 없어서, 방식과 시험 문제를 코드가 정하게 바꿈
- 새 표 `assistant_helper_drafts` (Dativus PostgreSQL, 백업 대상). AI 서버 안에서 뒤 작업이 하나 돌고, 대화 중에는 멈춤. 개인 모드에서만
- 테스트 700개·화면 25개 통과. 전체 평가 63문항 95.2%, 형식 100%, 라우팅 기본 100%. 틀린 세 문항은 전부터 틀리거나 들쭉날쭉한 것(m-rec-03은 배포본과 지시문이 같은 것을 확인)

### 2026-12-24 낮 · 서버 세션 — Dativus ERD 반영, 전용 샌드박스 컨테이너 추가

- 사용자 승인으로 ERD 그리기 병합·배포(`59e6a1c`)
- 사용자 승인으로 **새 컨테이너 `dativus-sandbox-1`** 추가(`7ccc61c`, 상한 256MB·평소 약 20MB). 네트워크·비밀·쓸 곳 없음, AI 서버와는 유닉스 소켓으로만. 코딩 답의 파이썬 실행 확인을 여기서만 돌리게 하고 다시 켬
- 운영에서 탈출 시험 15가지 모두 막힘: `docker exec dativus-fastapi-1 python -m evalset.sandbox_check`. 코딩 11문항 통과(100%)
- 샌드박스에 네트워크·볼륨·환경 변수를 더하거나, AI 서버에 도커 소켓을 주지 말 것

### 2026-12-24 새벽 · 서버 세션 — Dativus 비서 기능: 기능 안내 · 할 일·알림 · 아침 브리핑 (+ ERD, 병합 전)

- 사용자가 "추천 순서대로 끝까지, 병합도" 승인. 하나씩 시험하고 병합·배포함
- **기능 안내** `fad34fe`: 빈 대화방에 할 수 있는 일 카드, "뭐 할 수 있어?"는 코드에 적힌 목록으로, 답 아래 "이어서" 버튼
- **할 일·알림** `e4f0c67`: "내일 3시에 회의 알려줘", "매일 아침 9시에 …", "할 일 보여줘", "1번 끝". Dativus PostgreSQL에 표 `assistant_todos`가 새로 생김(이미 백업 대상). 알림은 웹 화면이 열려 있을 때만 뜸
- **아침 브리핑** `d3032a1`: 하루 첫 접속 때 오늘 할 일·어제 한 일·어제 커밋
- **ERD 그리기** `feat/erd`: 말이나 SQL로 캔버스에 관계도. 시험 끝, 병합은 승인 대기
- 샌드박스 격리를 버리는 컨테이너로 시험: 전에 뚫린 방법으로 os에 닿아도 인터넷·DB·서버 파일에 못 닿음. 설계안만 쓰고 만들지는 않음
- 테스트 654개·화면 24개 통과. 임시 AI 서버·시험용 DB는 모두 지움

### 2026-12-20 밤 · 서버 세션 — Dativus 답 형식은 코드가 (계획서 8번, `feat/answer-format`)

- 최종 답을 코드로 손질: 같은 주어 되풀이, 상투적 꼬리말, "한 줄로·세 줄로" 길이, 깨진 코드 울타리, 새어 나온 지시문 칸 이름
- 계획 질문은 모델이 단계만 JSON으로, 기간(1~3주차)은 질문의 전체 기간에 맞춰 코드가 나눔. 같은 질문 세 번 → 같은 표. 캔버스 제목을 질문에서
- 전체 평가 63문항: 형식 검사 통과 94.1% → 98.0%, 문항 통과율 96.8%, 라우팅 100%. 테스트 513개 통과. 사용자 승인으로 병합(`aea342a`), 자동 반영 완료(8086 응답 200, 운영 컨테이너에서 손질 확인). 이로써 로컬 LLM 개선 계획서 항목 모두 끝
- 운영 컨테이너 `/tmp/dv`에서 전체 평가 2번 돌리고 지움

### 2026-12-20 저녁 · 서버 세션 — Dativus 라우팅 예시 보강 (`fix/routing-examples`)

- 계속 틀리던 두 문항을 규칙으로: "A와 B 중 어떤 게 맞아?"는 비교(expert), "~가 뭔지 한 줄로"는 일반 답변(general)
- 라우팅 평가 기본·holdout 모두 100%, 테스트 483개 통과. 사용자 승인으로 병합(`9c400cc`), 자동 반영 완료(8086 응답 200)
- 운영 컨테이너 `/tmp/dv`에서 라우팅 평가만 돌리고 지움

### 2026-12-20 오후 · 서버 세션 — Dativus 코딩 답 속 코드를 돌려 확인 (계획서 1번, `feat/code-check`)

- 사용자 승인으로 병합(`404d608`). 자동 반영 완료(fastapi 새 코드, 8086 응답 200, 운영 컨테이너에서 실행 확인 통과)
- 코딩 답의 파이썬 코드를 허용 목록 검사 뒤 따로 띄운 프로세스에서 돌림(환경 변수 없음, CPU·메모리·파일 제한). 틀린 출력 주석은 실제로 고치고 실제 출력을 붙임, 오류면 한 번 다시 쓰고 그래도 오류면 알림
- 결과: 코딩·맥락 35회 중 34 통과(전에 떨어지던 r-cod-10 통과), 틀린 주석 1개 실제로 고침. 테스트 480개 통과
- 보안 점검으로 operator·string·typing 모듈과 `__`가 든 글자를 막음. 남은 위험은 결과 문서에 적음
- 운영 컨테이너 `/tmp/dv`에서 코딩 문항만 돌리고 지움

### 2026-12-20 낮 · 서버 세션 — Dativus 되묻기는 코드가 정한다 (계획서 5번, `feat/less-clarify`)

- 사용자 승인으로 병합(`f6b4be1`). 15:45 자동 반영 완료(fastapi 새 코드, 8086 응답 200)
- 대상이 빠진 질문인지 모델(약 7초) 대신 코드 규칙으로: 가리키는 말·막연한 말·요청 말투를 빼고 남는 낱말이 없을 때만 되묻는다. 모델은 묻는 말만 만든다
- 되묻기 평가 44문항 + 본 세트 15문항 모두 통과, 평가 파일 170문항에서 엉뚱하게 되묻는 문항 0. 대상이 적힌 요청은 판단 7초가 빠짐. 테스트 460개 통과. `823c4d4`
- 운영 컨테이너 `/tmp/dv`에서 되묻기 평가만 돌리고 지움(전체 평가는 안 돌림, 대신 170문항을 코드로 확인)

### 2026-12-20 새벽(5) · 서버 세션 — Dativus 추천 목록은 검색에서 찾은 이름만 (계획서 4번, `feat/no-invented-names`)

- 사용자 승인으로 병합(`233b828`). 14:12 자동 반영 완료(fastapi 새 코드, 8086 응답 200)
- 영화·책·노래 등 추천 질문: 코드가 검색 결과·본문에서 이름을 뽑고 모델은 그중에서만 고름. 설명은 원문 그대로, 없으면 "찾지 못했어요"
- 결과: names 3문항 3회 통과, 이름은 모두 출처에 있음. 처음 답은 10~16초(무료 검색이 대부분), 같은 질문은 1~2초
- 같이 고침: 섞인 문장이 많은 답은 전체를 한국어로 옮김(p-kor-01 3회 통과). 전체 평가 90.5%, 첫 글자 p95 9.9초. 테스트 456개 통과
- 운영 컨테이너 `/tmp/dv`에서 평가를 돌리고 지움(알림 올렸다 내림)

### 2026-12-20 새벽(4) · 서버 세션 — Dativus 외국 글자 고침이 답을 조각내던 것 (`fix/foreign-rewrite`)

- 사용자 승인으로 병합(`3b062fb`). 자동 반영 완료(fastapi 새 코드로 뜸, 8086 응답 200)
- 모델이 통째로 중국어로 답하면 고침이 글자를 지워 "Kafka partitionKafka,.."만 남던 버그 → 답 전체를 한국어로 옮김(약 5초), 안 되면 다시 물어 달라는 문장
- 문장 다시 쓰기 프롬프트에 예를 붙여 성공 1/3 → 5/6, 못 고친 문장은 깨진 채 두지 않고 뺌. 테스트 443개 통과. `36ce543`
- 운영 컨테이너 `/tmp/dv`에서 실제 모델로 몇 문장만 확인하고 지움(평가 세트는 안 돌림)

### 2026-12-20 새벽(3) · 서버 세션 — Dativus 첫 글자 빠르게 (계획서 6번, `feat/speed`)

- 사용자 승인으로 Ollama 메모리 한도 3500m → 4500m (`deploy/dativus/compose.dativus.yaml`), ollama 컨테이너만 다시 만듦. 모델 응답 확인(2.2GB / 4.4GB)
- 사용자 승인으로 병합(`e6c4207`, 3번 장단점 목록 포함). 자동 반영 완료(fastapi 새로 뜸, 8086 응답 200, 새 모듈 확인)
- `feat/compare-evidence` 위에 만듦(그래서 병합하면 3번 장단점 목록도 같이 들어감). `634aee8`
- 원인 셋: 대화 기록이 있으면 관계 뽑기가 답보다 먼저 로컬 모델을 잡음(약 5.5초) · "아까 말한 …"도 역질문 판단(약 7초) · 비교 답은 추천까지 다 만든 뒤 한 번에
- 고침: 관계 뽑기는 답이 끝난 뒤로(`after_answer`), 앞 대화를 가리키면 역질문 판단 생략, 비교 답은 코드가 만든 목록을 먼저 보내고 추천은 뒤에
- 결과(로컬 58문항): 느리던 문항 첫 글자 11~15초 → 3.7~7.7초, 첫 글자 p95 5.5초, 통과율 90.0%(떨어진 2문항은 이번 변경과 무관). 테스트 435개 통과
- 따로 찾은 것: 외국 글자 고침이 중국어 답을 "Kafka partitionKafka,.."처럼 망가뜨림(별도 버그) · Ollama가 한 번 메모리 부족으로 꺼짐(한도 3.5GB, 평소 2.7GB) → 한도를 올림(위)
- 운영 컨테이너 `/tmp/dv`에서 평가를 돌리고 지움(알림 올렸다 내림)

### 2026-12-20 새벽(2) · 서버 세션 — Dativus 비교표 칸마다 근거 (계획서 3번, 병합 전 `feat/compare-evidence`)

- 링크 요약(`4576c12`)을 사용자 승인으로 병합. 01:14 자동 반영 완료(fastapi `startup complete`, 8086 응답 200)
- 새 `ai_core/compare_evidence.py`: 선택지마다 웹 검색 → 번호 붙은 근거 줄 → 칸마다 값과 근거 번호. 코드가 칸을 확인하고 안 맞으면 "근거 없음". 같은 질문은 1시간 같은 답
- 같이 고침: 비교 선택지 뽑기, 평가 도구의 활동 기록 날짜(UTC→한국, 0~9시에 activity가 떨어지던 원인)
- 결과: 근거 없는 칸 0. 대신 빈칸이 많고 26~35초로 12/19(약 23초)보다 느림 → 병합 여부를 사용자에게 물음. 테스트 431개 통과
- 사용자 요청으로 근거 개선(상위 검색 결과 본문 읽기)을 시도했지만 나아지지 않음: 본문 6개 중 4개 못 읽음(블로그가 막음), ddgs 결과가 매번 다름, 3b가 칸을 뜻에 맞게 못 채움. **3번은 병합하지 않고 보류**. 다음 후보: 표 대신 "장단점 근거 문장 목록 + 추천 한 줄"
- 사용자가 그 방식을 골라 구현(`69e247c`): 검색 문장을 코드가 장점·단점으로 나눠 목록, 모델은 추천 한 줄만. React vs Vue 27~37초 → 14~18초, 같은 질문은 1시간 같은 답. 남은 한계는 무료 검색이 들쭉날쭉한 것. 병합 전
- 운영 컨테이너 `/tmp/dv`에서 평가를 돌리고 지움(알림 올렸다 내림)

### 2026-12-20 새벽 · 서버 세션 — Dativus 링크 요약 발췌 방식 (계획서 2번, 병합 전 `feat/link-digest`)

- 문장마다 출처(`7e79d4b`)를 사용자 승인으로 main에 병합. 00:12 자동 반영 완료(fastapi `startup complete`, 8086 응답 200, 화면 번들에 출처 표시 포함). 첫 5분은 push가 타이머 직후라 다음 회차에 반영됨
- 새 `ai_core/link_digest.py`: 코드가 원문에서 7문장을 고르고 모델은 줄이기만 한다. 숫자·영문이 원문에 없는 항목은 원문 문장으로 바꾼다. 링크는 1시간 캐시. 링크 뒤 질문도 읽게 함
- 위키백과 '파이썬': 61.3초 → 7~9초. "2.x와 호환" 오류가 사라짐. 평가 link 2문항 3회 모두 통과, 원문에 없는 숫자 0건. 테스트 420개 통과
- 운영 컨테이너 `/tmp/dv`에서 링크 문항만 몇 분 돌리고 지움(알림 없이 짧게). 결과: Dativus `docs/local-llm-baseline-2026-12-19.md`

### 2026-12-19 늦은 밤 · 서버 세션 — Dativus 문장마다 출처 (계획서 7번, 12/20 00:12 병합·반영 `7e79d4b`)

- 새 `ai_core/attribution.py`: 답의 사실 문장마다 이번 답이 본 자료를 코드로 대조한다. 판정은 출처 번호·확인 필요·출처 없음 세 가지. 모델은 번호를 고르지 않는다(bge-m3 유사도 + 숫자·낱말 대조)
- 서버는 답 뒤에 `[CITES]` 이벤트를 보낸다. 화면은 문장 끝 번호·"확인 필요"·접는 출처 목록을 보인다. 파일 이름(`소개.pdf`)이 줄바꿈으로 갈리던 것도 고침
- 평가에 "출처 붙은 사실 문장 30.0%"·"출처와 맞는 문장 75.0%(확인 필요 6)"를 넣음. 통과율 91.4%. 테스트 408개 통과, 화면은 Playwright로 확인
- 운영 컨테이너 `/tmp/dv`에서 평가만 3번 돌리고 지움. 서버 동작은 그대로
- 남은 문제: LOCAL_ONLY에서는 사실 문장의 70%가 출처 없이 나와서 틀린 말이 "출처 없음"으로만 표시된다. 2~4번(검색·근거)이 필요하다. 결과: Dativus `docs/local-llm-baseline-2026-12-19.md`

### 2026-12-19 밤 · 서버 세션 — Dativus 외국 글자 섞임 고침 (병합·반영 `bb1ee17`)

- `feat/eval-tune` main 병합(`2103e80`) → 15:48 자동 반영(fastapi 다시 만듦, 그 바람에 돌던 평가 1회가 끊김)
- `fix/foreign-chars`(`18f6299`) → main `bb1ee17`, 15:59 자동 반영(fastapi 다시 뜸, `startup complete`, 8086 200, LOCAL_ONLY=on 유지): 검수 마지막에 외국 문자 섞인 문장만 로컬 모델로 다시 쓰기 + main.py 정리 강화. AI 시험 396개 통과
- 평가는 브랜치 코드를 운영 fastapi 컨테이너의 `/tmp/dv`에만 올려서 돌림(`/app`·서버 프로세스 안 건드림): 로컬 통과 84.5% → 93.1%, 섞임 7 → 0, 시간 그대로

### 2026-12-19 저녁 · 서버 세션 — Dativus 평가 도구 다듬기 (계획서 0번 보완)

- `feat/eval-tune`(병합 전): 첫 글자 시간(`--stream`), 문항 간격(`--pace`), 외국 글자 규칙, 정답이 정해진 문항은 규칙 채점(`judge:false`), `rescore`
- 다시 잼: 로컬 통과 84.5%·첫 글자 p50 0.58초/p95 11.1초, Groq 94.8%. 낮의 75.9%와 차이는 대부분 판정 오류. 로컬 실패 9개 중 7개가 외국 글자 섞임 → 다음 고칠 곳
- Groq 오늘 한도를 다 씀(뒤쪽 9문항은 로컬이 대신 답함). 운영은 LOCAL_ONLY=on이라 영향 없음
- 운영 fastapi 컨테이너의 `evalset/` 파일만 새 버전으로 복사해 썼음(서버 동작과 무관, 다음 반영 때 원래대로)

### 2026-12-19 오후 · 서버 세션 — Dativus 화면 문제 7개 반영 + 로컬 LLM 기준선(0번)

- 계획서 `docs/local-llm-plan-2026-12.md`(PR 54)의 "화면 문제" 7개를 프론트만 고쳐 `fix/screen-issues` → 사용자 요청으로 main에 직접 병합(`7d58ec2`, 서버에 `gh`가 없어 PR은 못 엶). 14:41 자동 반영, frontend만 다시 뜸, 8086 응답 200. 빌드·시험 12개 통과, API 흉내 낸 Playwright로 1286px 확인
- 기준선: 운영 fastapi 안에서 평가 세트 58문항 full. 로컬(LOCAL_ONLY=on) 통과 75.9%·p50 3.4초 / Groq(이 실행만 off, `.env` 안 바꿈) 82.8%. Groq 시간은 사용량 제한으로 못 믿음. 판정(로컬 3b)이 맞는 답을 틀렸다고 한 문항이 있음. 로컬 답 6건에 중국어·태국어 글자 섞임 → `docs/local-llm-baseline-2026-12-19.md`(브랜치 `docs/local-baseline`, 병합 전)
- Playwright 이미지(`mcr.microsoft.com/playwright:v1.57.0-noble`) 받아 둠 — 화면 확인용

### 2026-12-18 저녁 · 서버 세션 — Dativus `LOCAL_ONLY=on` (외부 AI 끄기)

- 사용자가 서버에서 `.env`에 `LOCAL_ONLY=on` 한 줄을 넣음(Claude는 `.env` 접근이 막혀 있음) → `docker compose -p dativus … up -d`로 fastapi만 다시 만듦. 컨테이너 `LOCAL_ONLY=on` 확인, FastAPI `startup complete`, 8086 응답 200. 서버 Dativus 커밋 `862932c`(#49 LOCAL_ONLY 기능 포함)
- 효과: AI가 Groq 등 외부 모델을 부르지 않고 서버 로컬 모델(qwen2.5:3b)만 씀 → 답이 느리거나 품질이 낮을 수 있음. 되돌리려면 `.env`에서 `on` → `off` 후 같은 명령

### 2026-12-17 오후 · 서버 세션 — Dativus 로그인 토큰 서명 키 교체

- 목적: 방 접근 구멍(PR #27에서 막음, 서버 반영 확인)이 열려 있던 동안 발급된 토큰을 모두 끊기
- `.env`는 Claude가 읽을 수 없게 막혀 있어 사용자가 서버에서 직접 바꿈: 백업 `.env.bak-20261217`(600) → 새 무작위 값 하나로 `JWT_SECRET`·`JWT_SECRET_KEY` 둘 다 교체 (값은 어디에도 안 남김)
- Postgres `refresh_tokens` 2행 삭제 → 0
- spring·fastapi만 새 `.env`로 다시 만듦(`--force-recreate --no-build --no-deps`, 이미지는 직전 16:45 자동 반영이 만든 `0027f53`). 두 컨테이너 키가 서로 같고 바뀐 것을 지문(해시)으로 확인. Spring `Started`, FastAPI `startup complete`, 8086 응답 200 → 모든 사용자는 다시 로그인해야 함
- 자동 반영: 16:07~16:37엔 "이미 도는 중"으로 건너뛰었지만 16:42 실행이 잠금을 잡아 `b3dd3d9 → 0027f53` 반영 완료(16:45). 16:53 확인 때 잠금을 쥔 프로세스 없음(fuser·/proc/locks 비어 있음) — 16:07~16:37에 누가 쥐었는지는 흔적이 없어 못 찾음. 16:47 한 번은 timer가 :x2·:x7로 밀려 infra cron(`2-59/5`)과 같은 초에 겹친 것으로 보임
- Spring 시작 때 `chat_sessions.session_type` DDL 문법 오류 1건(서버는 정상 기동) — 원인 미확인

### 2026-12-16 밤 · 서버 세션 — Dativus PR #21(Dati 0.2.4) 병합·반영

- 사용자가 Windows PC에서 0.2.4를 빌드하고 목소리가 나오는 것을 확인한 뒤 병합을 요청함. main과 충돌 1곳(`ChatServiceTest`)은 브랜치 쪽을 살려 풀었음(null → "AI" 기본값 시험 유지). 합친 트리 시험: 데스크톱 37·프론트 2 통과, 서버 42/43(실패 1개는 DB가 있어야 도는 `ServerApplicationTests`, main에서도 같음) → Dativus main `b3dd3d9`
- 자동 반영이 22:47·22:52·22:57에 "이미 도는 중"으로 건너뜀. 원인(추정): `dati-auto-update.timer`가 `OnUnitActiveSec=5min`이라 실행 시각이 밀려 :x2·:x7이 됐고, 같은 잠금을 `flock -n`으로 잡는 infra 자동 반영 cron(`2-59/5`)과 같은 초에 겹침. 그래서 같은 명령을 직접 한 번 돌림 → 22:58 `dativus: 완료 b3dd3d9`, spring·frontend 다시 만듦, 8086 응답 200
- 남은 일: 겹침이 다시 생기지 않게 하려면 Dativus `deploy/auto-update.sh`의 `flock -n`을 짧게 기다리는 `flock -w`로 바꾸는 게 좋음(Dativus main 변경이라 사용자 확인 필요). 0.2.4 설치 파일 서버 올리기는 PC에서(서명 키는 PC에만)

### 2026-12-16 낮 · 서버 세션 — 서버 소음: Brain_Data 쉬는 동안 CPU 고침

- 증상: 실험이 없는데 팬 소리. 운영 Brain_Data ClickHouse 0.7~1.5코어, Kafka 순간 2코어, CPU 79°C (12/13부터 계속)
- 원인: ClickHouse `system.metric_log`(컬럼 1,435개) 합치기가 1GB 상한에 막혀 끝없이 재시도(오류 로그 12시간마다 1GB) · Kafka 건강 확인이 5초마다 자바 실행
- 고침: Brain_Data main `64b3a47`(작은 서버 설정·건강 확인 60초) → 자동 반영 13:09로 두 컨테이너 다시 만듦 → 감시 표 `TRUNCATE`(컨테이너 안 비밀번호 그대로 사용, 출력 안 함)
- 결과: ClickHouse 약 7%, Kafka 약 2~9%, CPU 66°C, 서버 96% 쉼. 데이터 그대로(activity_segments 150행), Kafka 소비자 5개 다시 붙음, Dativus 200
- 기록: Brain_Data `docs/devlog/2026-12-16.md` (`d23eaf9`). 이어서 `feat/h1-floor`(묶음 250ms·처리 능력 2,800)도 main 병합(`7904efa`) — 자동 반영됐고 운영 Kafka·ClickHouse는 다시 만들어지지 않음(Flink 안 띄움)

### 2026-12-15 자정 · 서버 세션 — Brain_Data H1 통과 (묶음 250ms 적용)

- 23:20~23:48 `e1bench`에서만. 목소리 서버 껐다가 다시 켬(health ok), Dativus 200, `e1bench` stop
- Flink 작업 셋의 묶음 시간 250ms를 코드에 넣고 제어기 처리 능력 기본값 2,800 → 4배 폭증 신선도 p99 **1.27 · 1.17 · 1.48초**, 구매 0.5초, 평소 날 70배속 1.87초
- 기록: Brain_Data `feat/h1-floor` (`bd5311b`, main 미병합). 홈랩 운영 Brain_Data는 Kafka·ClickHouse만 띄우므로 병합해도 돌던 서비스는 그대로

### 2026-12-15 밤 · 서버 세션 — Brain_Data H1 '4초 바닥' 원인 찾음

- 19:00~23:00 `e1bench`에서만. 목소리 서버 껐다가 다시 켬(health ok), Dativus 200, `e1bench` stop. `feat/h1-diagnose`는 main 병합(`4e087cf`, 자동 반영)
- 원인: **PyFlink 묶음 시간 1초** — 많이 거를수록 파이썬 단계 묶음이 시계로만 끝나 신선도가 약 4초에서 막힘
- 100ms: E2 폭증 p99 1.2~1.7초(1초일 때 4~6초) · 250ms: 바닥 고정 1.26초, 처리 능력 약 10% 손해(2,821 통과·3,205 실패)
- 제안(적용 전): 250ms + 제어기 처리 능력 2,800. 기록 Brain_Data `feat/h1-floor` (`f4f2850`, main 미병합)

### 2026-12-15 저녁 · 서버 세션 — Brain_Data H1 진단 (읽기 한계)

- 18:00~18:45 `e1bench`에서만. 목소리 서버 껐다가 다시 켬(health ok), Dativus 200, `e1bench` stop
- 바닥(조회 2%·장바구니 25%) 고정: 16,192건/초까지 p99 약 4초 통과, 19,399건/초에서 24.6초 → **읽기 한계 약 16~19k건/초**. 거르기 비용 실측 약 0.14 (제어기 가정 0.05의 3배)
- E2 폭증(12,800)은 한계 아래 → 4~6초 중 0~2초는 반응 지연. 바닥까지 거르면 p99 약 4초로 바닥을 침(원인 미확인)
- 기록: Brain_Data `feat/h1-diagnose` (`c926a86`, main 미병합)

### 2026-12-15 오후 · 서버 세션 — Brain_Data H1 재측정·H2 실측

- 15:00~17:20 `e1bench`에서만 측정, 운영은 그대로. 목소리 서버 그동안 껐다가 다시 켬(health ok), Dativus 200, `e1bench` stop
- 재생기에 `--amplify`(시간 압축 없이 폭증 구간 복제)를 넣어 E2를 다시 잼: 4배 폭증에서 제어기 끔 p99 약 121초 → 켬 **약 5초 (3회 중 2회 통과, H1 경계)**. 앞의 10~11초는 빨리 감기 탓이었음
- H2 실제 스택: 1분 오차 범위 적중률 90~96%, 통과 10%의 5분 오차 p95 **7.2%** — PC 계산과 같음. 기획서 기준 ③(3%) 갱신 요청이 실측으로 뒷받침됨
- 실수: 처음 H2 도구가 ③을 카테고리별로 재서 숫자가 부풀었음 → 정의대로 고쳐 다시 잼
- 기록: Brain_Data `feat/e1-baseline` (`88cd1b2`, main 미병합 — 사용자 확인 필요)
- 사용자 결정(17:30): ① 기획서 H2 ③ 3% → **8%** 갱신(Claude Docs 기획서·Brain_Data 문서 `b32df85`) ② H1 여유는 추천 후 결정 ③ `feat/e1-baseline` → Brain_Data main 병합(`6f8c6c6`)
- **Brain_Data 자동 반영 켬**: `~/hub/dativus/deploy/auto-update.env`에 `BRAIN_DIR=/home/dg/hub/brain_data`, `BRAIN_UP`(README의 kafka·kafka-init·clickhouse 명령과 같음), `BRAIN_HEALTH=http://127.0.0.1:8123/ping` (원본은 `.bak-20261215`). 기존 타이머가 5분마다 Brain_Data main도 받는다. 첫 반영 `6f8c6c6` 확인 — 컨테이너는 다시 만들어지지 않음, ClickHouse·Dativus 정상

### 2026-12-15 낮 · 서버 세션 — Brain_Data E1 폭증 날 · E2 폭증 대응

- 측정은 `e1bench`에서만, 운영 `data-brain`·Dativus는 그대로. 목소리 서버는 13:00~14:35쯤 껐다가 다시 켬(health ok), Dativus 200 확인. `e1bench`는 stop(볼륨 남김)
- E1 폭증 날(11/17): **25배속 ≈ 3,200건/초** 3/3 통과, 27배속부터 실패. 평소 날(75배속 ≈ 2,600건/초)보다 높음 → 빨리 감기 때문에 생기는 1분 칸 비용 가설이 맞는 쪽
- E2(100배속 폭증, 병렬 2, 처리 능력 3,200): 제어기 끔 신선도 p99 **약 190초** → 켬 **약 11초**, 구매 지연 2초 그대로, 장애 0. **H1(5초)은 미달** — 조회 비율이 바닥(2%)까지 내려가 남은 밀림은 시간 압축의 칸 비용으로 추정
- 기록: Brain_Data `feat/e1-baseline` (`96c5b18`, main 미병합 — 병합 전 사용자 확인)
- 다음: H1을 시간 압축 줄인 폭증으로 다시 재기 → H2 실측 (사용자 승인 후)

### 2026-12-15 새벽 · 서버 세션 — Brain_Data E1 기준선 (평소 날 확정)

- 사용자 허가(다음 날 09:00까지)로 밤새 진행. 측정은 `e1bench` 프로젝트에서만, 운영 서비스는 안 건드림. 목소리 서버는 실험 동안 껐다가 아침에 다시 켬(health ok)
- 결과: 11/5 가장 바쁜 2시간 기준 **75배속 ≈ 2,600건/초에서 신선도 p99 5초 경계**, 80배속부터 23초 넘게 무너짐
- 반복 실험이 자꾸 무너진 원인: Flink TaskManager **Metaspace 부족**(작업을 수십 번 올리면 쌓임) → 실행마다 TaskManager 재시작하게 고침
- 09:00가 지나 11/17 정밀 측정·E2는 시작하지 않음. 측정 스택은 멈춰 둠(`docker compose -p e1bench … stop`, 이미지·컨테이너 남김)
- Brain_Data 브랜치 `feat/e1-baseline` (`c18fc3e`), main 병합 전

### 2026-12-14 밤 · 서버 세션 — Dativus PR #23(서버 목소리 API) 시험 후 병합·반영

- 시험(운영 컨테이너 안 건드림): PR 코드를 운영 fastapi 이미지로 따로 띄워 실제 `dati-voice`에 연결, 토큰 검사만 대체 → 11개 모두 통과
  (허락된 계정만 켜짐·다른 계정 403, 감정 4종 실제 wav, 같은 글은 캐시 0.002초, 꺼짐 503, 못 닿음 502). 단위 테스트 6개 통과
- 연결: `deploy/dativus/compose.dativus.yaml` fastapi에 `VOICE_URL=http://dati-voice:9880` 등 (`auto-update.env`는 안 고침 — 자동 반영 명령이 이 파일을 씀). `VOICE_ALLOWED_USERS`는 사용자가 `.env`에 넣어 둔 값
- Dativus main `7ab2844`로 병합(배포 키) → 자동 반영 21:41 완료. 토큰 없이 부르면 401, Dativus 200. 목소리 파일·모델은 커밋 안 됨 확인
- 남은 것: PC에서 Dati 0.2.4(PR #21)로 실제 재생 확인 (사용자)

### 2026-12-14 밤 · 서버 세션 — Brain_Data `feat/e1-prep` main 병합 + 홈랩 Kafka 볼륨 적용

- 사용자 승인으로 Brain_Data main에 병합(`898f94e`, 테스트 114개 통과). E1은 병렬 2로 확정
- Brain_Data는 자동 반영 대상이 아님(`auto-update.env`의 `BRAIN_DIR` 비어 있음) → `~/hub/brain_data`를 손으로 `pull --ff-only` 후
  `docker compose -f docker-compose.yml -f …/brain-data.homelab.yaml --profile core up -d kafka kafka-init clickhouse`
- Kafka만 새로 만들어짐 → 볼륨 `data-brain_kafka-data`, 빈 상태로 시작해 토픽 19개 다시 생성. ClickHouse는 그대로(창 기록 66행 유지), Kafka 엔진 소비자 다시 붙어 읽는 중. Dativus 200
- 밤 작업(`night.sh`)은 ClickHouse만 읽어 영향 없음

### 2026-12-14 밤 · 서버 세션 — Brain_Data 전체 흐름 처리량 + E1 홈랩 확정 (ADR-0026)

- 사용자 결정: E1은 EC2 대신 홈랩. 전체 흐름(제어기·ClickHouse 포함)도 측정
- ⚠ Brain_Data 검증 도구는 원래 `data-brain` 이름을 그대로 써서, 홈랩에서 돌리면 **운영 중인 Dativus용 Kafka 토픽·ClickHouse를 지울 뻔했다** → 대상 설정 + `guard()`(운영 스택이면 멈춤) 추가, 막히는 것 확인. 운영 `data-brain-*` 컨테이너는 내내 그대로(22시간 연속 실행)
- 결과 (3회 중앙값): 병렬 1 **1,722** · 병렬 2 **3,004** · 병렬 4 **4,822**건/초. 병렬 4는 5번 중 2번 Flink 작업이 재시작돼 무너짐(원인 미확정) → **E1은 병렬 2**
- 측정 동안 목소리 서버만 껐다가 다시 켬. 병렬 4(TM 3대) 때 여유 메모리 약 4GB까지 내려감
- Brain_Data `feat/e1-prep` (main 병합 전). 저장소 이름이 `Brain_Data`로 바뀌어 push 주소 갱신

### 2026-12-14 밤 · 서버 세션 — Brain_Data 홈랩 처리량 측정 (E1을 집 서버에서 할 수 있나)

- 사용자: "서버를 샀는데 EC2를 또 빌리는 건 별로" → 홈랩에서 먼저 잼
- 데이터: REES46 공식 배포본 2.9GB를 `~/hub/brain-data-src/data/`에 받아 Parquet 4.4GB로 (gitignore). 원본 압축 파일 2.9GB도 남아 있음 (지워도 됨)
- 운영 중인 `data-brain`(Dativus용 kafka·clickhouse)과 겹치지 않게 프로젝트 `e1bench`·포트 39092/18081로 따로 띄웠다가 `down -v`로 지움. 측정 중 Dativus 계속 200
- 결과 (Flink 메인 작업만, 3회 중앙값): 병렬 1 **1,749** · 병렬 2 **3,249** · 병렬 4 **5,034**건/초. PC는 1,234. 100배속 평균 2,600 → **병렬 2부터 넘음**
- 목소리 서버(`dati-voice`)는 측정 동안만 껐다가 다시 켬 (health ok). 측정 중 여유 메모리 최저 약 5.4GB
- Brain_Data `feat/e1-prep` `09c055c`

### 2026-12-14 저녁 · 서버 세션 — Brain_Data E1 준비 (브랜치 `feat/e1-prep`, main 병합 전)

- 서버에 개발용 clone `~/hub/brain-data-src` (배포 키 `~/.ssh/brain_data_deploy`로 push). 자동 반영용 `~/hub/brain_data`는 그대로
- **Kafka 볼륨** (`56493b2`): `KAFKA_LOG_DIRS=/var/lib/kafka/data` + `kafka-data` 볼륨. 버리는 프로젝트로 down/up 뒤 메시지 3건 남는 것 확인
  - ⚠ main에 병합되면 홈랩 축소판 Kafka도 볼륨으로 바뀜 → 처음 한 번 빈 상태로 시작. `deploy/dativus/brain-data.homelab.yaml`의 "볼륨 없이" 주석도 그때 고칠 것
- 처리 건수 로그(ADR-0019)·salt(ADR-0022)는 **이미 구현돼 있었음** → 그쪽 devlog 체크만 고침
- **E1 Terraform** (`57f12be`): `infra/terraform/base`(결과 S3 버킷 + 월 예산 경보), `e1`(스팟 EC2 1대, 들어오는 포트 0개·SSM 접속, `max_hours` 뒤 자동 종료·삭제). fmt·validate 통과, **apply 안 함 — AWS 띄우기 전 사용자에게 물음**

### 2026-12-14 오후 · 서버 세션 — 목소리 서버 중국어 BERT 빼기 (메모리 약 1.6GiB 절약)

- `~/hub/dati-voice-src` (`feat/voice-server` `01f9eac` 위): `dati_voice_server.py`가 BERT 모델을 올리지 않게 (`text_lang`이 늘 `ko`라 안 쓰임) → 다시 빌드
- 메모리: 쉬는 중 3.97 → **2.34GiB**, 말한 뒤 3.83 → **2.99GiB**. 서버 여유 5.4 → 6.2GB
- 감정 8개 모두 소리 남(3.3~3.9초), 첫 소리 2.5~3.8초. 평소 3회: 첫 소리 2.77·2.14·3.18초 / 전체 6.83·6.68·6.10초 (전과 같은 범위)
- `42c2037` (안내서 경로도 `dati-voice-src`로 고침) — 배포 키(`~/.ssh/dativus_deploy`) 등록 뒤 `feat/voice-server`에 push. `.env`에 `VOICE_ALLOWED_USERS` 넣음(사용자). PR #23 병합은 PC에서 #21 재생 시험 뒤

### 2026-12-14 오후 · 서버 세션 — Dati 목소리 서버(dati-voice) 띄움

- Dativus `feat/voice-server`(`8162575`)를 `~/hub/dati-voice-src`에 따로 clone. 사용자가 올린 `voice/`·`models/`(1.4GB)를 `~/hub/dativus/voice-server/`에서 그쪽으로 mv (`~/hub/dativus`는 그 외 안 건드림, 빈 `voice-server/` 폴더만 남음)
- `DEPLOY-VOICE.md` 2~4장대로: `docker compose -p dati-voice -f docker-compose.voice.yml up -d --build` (빌드 7분, 이미지 6.0GB). `127.0.0.1:9880`, `dativus_default` 네트워크에 `dati-voice`. 바깥에 안 엶
- 3장 속도 3회 (같은 문장, 소리 약 3.6초): curl total 6.24 / 6.51 / 5.82초 · 컨테이너 안 실제 첫 소리 3.10 / 2.98 / 1.99초 (전체 6.5~6.7초)
- 메모리: 컨테이너 **3.83GB / 5GB** 상주 → 서버 여유 8.7GB → **5.4GB**, zram 0.6GB 사용 시작
- Dativus 쪽 연결(`VOICE_URL` 등, 5장)은 아직 — Dativus 저장소 작업

### 2026-12-14 · 서버 세션 — 제자리 깨우기 방식 (메모리 약 3.5GB 확보)

- **새 `deploy/wake`**: 127.0.0.1:8084에 늘 떠 있는 Caddy(12MB). 깨어 있으면 제자리(새 포트 18084)로 넘기고, 잠들어 있으면 "깨우는 중" 화면(503 — 502는 Cloudflare가 자기 화면으로 바꿔서)
  - 화면이 JS로 `POST /__wake` → 접근 기록(머리말·IP 지움)에 남음 → `runner.py`(dg cron, 10초)가 읽고 `start`. JS 없는 봇은 못 깨움
  - 마지막 정상 응답·켜진 시각에서 **2시간** 지나면 `runner.py`가 `stop`. 둘 다 관리 화면 작업 기록에 남음
  - 실측: 깨우기 요청 → 사용 가능까지 **약 80초**
- 관리 화면: 잠든 프로젝트는 "☾ 잠듦"(빨간 꺼짐 아님), 응답 확인 생략. "깨우기 입구" 카드 추가
- 백업: 잠든 프로젝트는 덤프 대신 지난 덤프 유지(`latest.prev` 경유) — 임시 폴더로 시험 통과. **사용자가 `sudo bash infra/backup/install.sh` 다시 실행해야 적용**
- 메모리(available): 깨어 있음 5.2GB → 잠듦 8.7GB, 스왑 1.8 → 1.2GB
- 겪은 일: ① runner.py를 저장하자마자(12:25) 사용 기록이 없어 "2시간 안 씀"으로 바로 끔 — 의도한 동작이 조금 일찍 된 것 ② caddy 실행 파일의 권한 표시 때문에 `cap_drop: ALL`만으론 실행 불가 → `NET_BIND_SERVICE` 추가 ③ 전환 중 제자리 몇 분 접속 안 됨
- ⚠ 제자리 시간표 타이머(미설치)는 설치 때 잠든 상태를 고려해야 함 (`deploy/jejari/README.md`)
- 사용자가 백업 설치 다시 실행 (12:4x) → 오늘 밤부터 잠든 제자리는 지난 덤프 유지
- 관리 화면: 여유 메모리 경고(2GB 주의·1GB 위험) + 메모리 타일에 "7일 최저 여유" (Prometheus `min_over_time`)
- zram: `infra/zram/` (systemd-zram-generator, 최대 4GB zstd, 우선순위 100, swappiness 100) — 사용자 설치 후 `swapon`에 zram0 확인

### 2026-12-13 23:20 · 서버 세션 — Dativus PR #14(작업 대시보드) 반영 확인

- 타이머가 `6ca6585`(PR #14)를 22:22에 반영했음(journal "완료 6ca6585")
- 그런데 fastapi의 `BRAIN_CLICKHOUSE_URL`이 **빈 값** → 작업 대시보드가 꺼져 있었음. Dativus 서버용 덧씌우기(`deploy/docker-compose.server.yml`)엔 기본값이 있지만 homelab은 우리 `compose.dativus.yaml`을 써서 빠짐
- `compose.dativus.yaml` fastapi에 `BRAIN_CLICKHOUSE_URL: http://clickhouse:8123` 추가 → 자동 반영 스크립트를 손으로 돌려 `bda61f9`(PR #15~17 포함)로 다시 띄움
- 확인: 대시보드 켜짐, fastapi → ClickHouse `databrain.activity_segments` 읽기 성공, 8000·8086 200

### 2026-12-13 밤 · 서버 세션 — OS 업데이트 확인, 관리 화면 3차(브라우저 터미널)

- 사용자가 `apt upgrade` 실행(docker 29.10.2, tailscale 1.106.5 등 19개). 재부팅 불필요, 컨테이너 28개·사이트 전부 정상 확인
- 관리 화면 3차: 위쪽 **터미널 ↗** → `/term` (xterm.js). 앱이 웹소켓에서도 Access JWT + Origin 검사 → 유닉스 소켓 → ttyd(dg) → tmux `web`
  - ttyd는 공식 정적 바이너리 1.7.7(`~/.local/bin`, SHA256 확인). apt 패키지는 root `login` 서비스를 켜서 안 씀. TCP 포트 없음
  - 동시 2창, 30분 무입력이면 연결만 끊김. 열고 닫기 기록은 `docker logs admin-admin-1`
  - dg crontab `* * * * * term.sh` (꺼져 있으면 다시 켬). 테스트 34개 통과
- 사이트: 제자리·Dativus 카드에 "데모 사이트 ↗" 버튼 — 사용자 확인 뒤 main 병합, 반영 확인

### 2026-12-13 · 서버 세션 (관리 화면 1차 · Dativus 자동 반영 준비)

**한 일**
- `deploy/admin`: FastAPI 관리 화면 (읽기 전용)
  - 서버 지표 타일과 그래프 (Prometheus)
  - 프로젝트별 상태·응답·컨테이너 메모리·로그 (로그는 가림)
  - 백업·cron·밤 작업 기록
- 보안
  - 앱이 모든 요청에서 Cloudflare Access JWT를 검사하고, 설정이 비면 403
  - docker는 GET만 허용하는 프록시를 거친다 (정지·exec·archive·export는 403)
  - 테스트 28개 통과. 스크린샷으로 화면 확인
- `deploy/admin/collect.py`: dg crontab 2분마다 → `~/.local/state/homelab-admin/host.json`
- Dativus
  - 캐릭터(Dati 데스크톱 앱)는 이미 main에 있음. 사용자가 0.2.0 설치 파일을 올려 `/download/`에서 받을 수 있음
  - `feat/auto-update` 15장 검토
    - `deploy/auto-update.env`를 만들었고, 띄우는 명령은 지금 배포 그대로 썼다
    - 브랜치의 스크립트를 한 번 손으로 실행해 `5586b79 → 204abd6`이 반영됐다
    - 타이머는 스크립트가 main에 들어온 뒤 설치한다
- 이후
  - Dativus main(`7a13108`)을 받아 frontend를 다시 띄움
  - `infra/auto-update/auto-update.sh` (dg cron 2-59/5): 스펙 오디세이(커밋 번호로 빌드, 첫 반영 `86410c9`)·라이프코치(main일 때만). Dativus 타이머와 같은 잠금
  - 관리 화면: Cloudflare Access 앱(본인 이메일 정책) + 터널 `admin.donggyun.app` 연결, 사용자 로그인 확인
- 관리 화면 2차
  - 업데이트·켜기·끄기·재시작 버튼. 앱은 요청 파일만 남기고, `runner.py`(dg cron 1분)가 정해 둔 동작만 실행한다
  - 새 커밋 감지는 collect.py가 10분마다 한다
  - 제자리는 버튼으로만 반영한다 (DB·인프라 변경 커밋은 거부)
  - 반영 함수는 `infra/auto-update/lib.sh`로 모았다. 꺼 둔 프로젝트는 자동 반영이 건너뛴다
  - 시험
    - 사이트 끄기 요청은 rejected
    - Brain 켜기(이미 켜짐)는 done
    - 제자리 업데이트(새 커밋 0)는 "이미 최신"
    - API 테스트 30개 통과
- 라이프코치: 인증 수정 PR #6 squash 병합(`71f2ffd`, CI 4개 통과) → 서버 소스를 main으로 바꿈. 내용이 같아 다시 빌드하지 않음
- 사이트 "서버" 섹션 (`ee68bde`, 스크린샷 확인 후 병합)
  - 관리 화면 링크를 달았다
  - 운영 주소 6개, 구성도 갱신
  - 백업 카드를 운영 중으로 바꿨다
- Dativus 자동 반영 타이머: 사용자가 설치함 (dg로 실행). 21:40·21:45 실행 모두 success

### 2026-12-13 · 서버 세션 (Dativus 축소판 배포)

**한 일**
- 오라클 가입이 막히고 새 서버 구입은 미룸 → homelab에 Dativus를 줄여서 올림 (제자리는 그대로 둠)
- Brain_Data: kafka·kafka-init·clickhouse만 띄움 (Flink 등 뺌). 토픽 3개·ClickHouse 표 확인. ClickHouse에 데이터 볼륨 추가 (원본엔 없음)
- Dativus: 안내서 8장대로 `.env` 생성(값 출력 안 함, Brain 토큰 두 쪽 일치 확인). Ollama는 컨테이너로, fastapi는 CPU torch로 빌드
- 확인: frontend 200, `/ai/` 200, 로그인 빈 요청 401, fastapi → kafka·ollama 연결, Spring 6초 기동
- 메모리: fastapi가 3GB 상한에 부딪혀 스왑으로 밀림 → 3.5GB로 올림. 그 뒤 사용 가능 약 7GB, 스왑 2.7/4GB

**남은 일**
- ~~터널 경로·`GROQ_API_KEY`~~ ✅ 공개 주소 `/`·`/ai/` 200, http→https 301 확인
- 사용자: 브라우저로 가입·로그인·대화 확인
- ~~밤 작업~~ ✅ `deploy/dativus/night.sh` (Flink 단계 뺌, make·venv 없이), dg crontab 04:20, 손으로 한 번 실행 통과
- Dativus DB 백업: 예시·문서 반영. 사용자가 `/etc/homelab/backup.env`의 `POSTGRES_TARGETS`에 `dativus:dativus_db` 추가 필요
- Neo4j·Chroma·ClickHouse 볼륨 백업은 방법 미정

### 2026-12-13 · 서버 세션 (Dativus 안내서 검토)

**한 일**
- Dativus·Brain_Data를 `/home/dg/hub/`에 받음 (참고·백업용으로 둠)
- `docs/server-deploy`의 `docs/deploy-server.md` 2장(서버 점검)만 실행 → 메모리(전체 14GB, 남은 약 7GB)·GPU 없음·포트 겹침(8080·8081·3000·9090, 80/443은 터널 방식) 때문에 멈추고 보고
- 사용자 결정: Dativus는 오라클 무료 ARM. 안내서가 그에 맞게 고쳐짐 (`7ca6b16`, `5586b79`). 검토해서 지적한 3개(터널 방식이면 Ollama 방화벽 규칙 빠짐, 문구, cloudflared 버전 고정) 모두 반영 확인

- 오라클 가입 시도 → "계정을 생성하는 중 오류" (VPN·Tailscale exit node·카드·브라우저 문제 아님 확인). oracle.com 프로필(SSO)은 있고 클라우드 계정(테넌시)은 확인 안 됨. Cloud Support Chat(OCI Account Creation → Sign-Up) 대기 중 상담원 연결 안 됨 (한국 오후 = 미국 새벽)

**남은 일**: Dativus 배포 **잠시 미룸** (사용자 결정 2026-12-13). 오라클 지원 채팅을 미국 업무시간(한국 밤 11시~새벽)에 다시 → 계정 해결되면 인스턴스(오사카, A1 4 OCPU·24GB) → 그 서버에서 안내서 2장부터. 안 되면 대안: homelab 메모리 32GB 증설

### 2026-12-12 · 서버 세션 (라이프코치 인증 수정·배포)

**한 일**
- Life-Coach 인증 수정 (`fix/per-device-auth` 브랜치, push 완료, PR·main 합치기는 아직):
  공용 API 토큰(웹 번들에 노출) + 요청이 적어 보내는 `uid` → **기기별 토큰**. 앱이 처음 실행될 때 등록해 기기 토큰(앱 전용)과 공유 코드(가족 조회·복약용, 다시 만들 수 있음)를 받고, uid는 서버가 토큰에서 정한다. 서버엔 해시만 저장. 알약 분석(Gemini)·기기 등록·푸시 하루 한도
- 확인: 백엔드 테스트 25개 통과(남의 데이터 읽기·쓰기 차단 포함), 웹 테스트·빌드 통과. **안드로이드는 서버에 도구가 없어 빌드 못 해 봄**
- 서버에 Life-Coach 전용 배포 키 추가 (사용자가 만들고 GitHub에 쓰기 권한으로 등록). `/home/dg/hub/life-coach`의 push 주소만 `github-life-coach` 별칭
- `deploy/life-coach/` 만들고 띄움: 화면·API를 한 주소로(caddy), Postgres, `127.0.0.1:8085`. 확인: 화면 200, `/health`, 토큰 없으면 401, 공유 코드로 데이터 전송 403, 접속자 IP가 Cf-Connecting-Ip로 들어옴. 메모리 약 120MB. 시험 데이터는 지움
- 백업에 PostgreSQL 추가 (`POSTGRES_TARGETS`, pg_dump) + 복구 시험(`test_postgres`). 서버 안에서 dg로 시험: 덤프 → 임시 Postgres에 복구, 표 12개 확인
- 사용자가 `lifecoach.donggyun.app` 터널 연결 → 공개 주소 확인(화면 200, 토큰 없으면 401, http→https). 백업 적용 → 16:18 R2 사본 `3d4f88d0`(덤프 4개 + `.env` 3개)
- 발견·수정: restic 정리가 경로 묶음 기준이라 백업 대상이 바뀔 때마다 예전 사본이 따로 남음 → `--group-by host,tags` (**`infra/backup/install.sh` 다시 실행해야 적용**)

**남은 일**: "현재 상황" 남은 할 일 5번 (터널 연결·백업 적용은 사용자)

### 2026-12-12 · WMS 담당 세션 (사이트 카드 꾸밈)

**한 일** (사용자 직접 요청. 사이트 디자인은 원래 디자인 세션 몫이라 여기 남김)
- 프로젝트 로고를 제목 왼쪽에 흰 타일로 추가 (`site/assets/logos/`): 제자리·Dativus(새 엠블럼만 잘라 씀)·스펙 오디세이·Life Coach·DownMart(물류 창고)·Merge Conflict. 각 저장소의 원본에서 가져옴. 공부 기록은 로고가 없어 새로 만듦(`study-notes.svg`: 스프링 공책 + `</>`)
- 사이트 로고를 DG 모노그램(원형 배지에 D·G 겹침)으로 교체: `favicon.svg`·`favicon-32.png`·`apple-touch-icon.png`(사각 꽉 찬 배경), 상단 바 "강동균" 옆, 링크 미리보기 `og.png` 오른쪽 위
- `site/index.html`: 카드마다 프로젝트·기능 컨셉에 맞는 배경색, 그라데이션 테두리, 위쪽 무늬 띠, 오른쪽 아래 아이콘 추가
  - 제자리: 노을빛 + 기차 선로 띠, 기차 아이콘, 승차권 점선 · Dativus: 보라→청록, 점 격자, 노드 그래프 · 스펙 오디세이: 금빛 점선 항로, 나침반
  - Life Coach: 심전도 띠, 하트 · 물류 창고: 안전 줄무늬, 쌓인 상자 · Merge Conflict: 금빛(천사)↔붉은빛(악마) 테두리, `<<<<<<< ======= >>>>>>>` 표시 · 공부 기록: 줄 공책 + 여백선
  - 포트폴리오: 타임라인 점·선, 기술 분야별 색 · 서버: 구성도를 터미널 창으로, 카드별 색·아이콘(지구·방패·브랜치·그래프). 준비 중 칸은 그대로 점선
- 색은 `--t-*` 토큰으로 밝은·어두운 테마 세 곳에 정의. 인쇄 때는 꾸밈을 끔. 390px 가로 스크롤 없음, JS 오류 없음 확인
- 새 카드에 쓰려면 `class="card glass themed t-이름"` + `<span class="deco" aria-hidden="true"></span>`

### 2026-12-12 · WMS 담당 세션 (Merge Conflict 도메인)

**한 일**
- 사용자가 Cloudflare Pages `merge-conflict` 프로젝트에 사용자 설정 도메인 `game.donggyun.app` 연결 (CNAME `game` → `merge-conflict.pages.dev`, 자동 생성). 접속 확인함
- 사이트 Merge Conflict 카드 "플레이하기" 버튼 → `https://game.donggyun.app` (예전 `merge-conflict.pages.dev`도 계속 동작)
- 서버·터널과는 무관 (Pages가 직접 서비스)

### 2026-12-12 · 서버 세션 (백업에 Oracle·MongoDB 추가)

**한 일**
- `infra/backup` (`3947f3c`): `ORACLE_TARGETS`(expdp) · `MONGO_TARGETS`(mongodump) 추가, 복구 시험이 최신 사본의 덤프 전부를 종류별로 시험
- 서버에서 sudo 없이 시험(임시 설정, R2 끔): 덤프 3종 성공 → 복구 시험 Oracle 표 48개 2,024행 · Mongo 컬렉션 6개 · MySQL 표 58개 757행
- 사용자가 install.sh 재실행·backup.env 수정 → 15:07 실제 백업 성공 (Oracle 420KB 49초, R2 사본 저장)

**실수 · 교훈**
- Oracle 임시 컨테이너를 `--network none`으로 띄우면 기동 실패(ORA-00600 ksipc: 사설 IP 없음) → `--internal` 임시망
- 새 Oracle DB에는 `DATA_PUMP_DIR` 폴더가 아직 없음 → 경로를 DB에 묻고 만든 뒤 덤프를 넣음
- expdp는 표준 입력으로 비밀번호를 받지 않음 → `/ as sysdba` + `ORACLE_PDB_SID`로 비밀번호 없이

### 2026-12-12 · WMS 담당 세션 (Project01 웹 기능 보강)

**한 일**
- Project01 웹(`web` 브랜치)과 Swing(`master`)을 비교해 웹에 빠진 기능을 옮김 → `web` `46d64a8`
  - 창고 배치도(`map.html`, `/api/warehouse-map`): 블럭 끌어서 이동, 카테고리/유통기한 보기, 검색, 포화 예상, 로트 상세, 오른쪽 클릭 바로 가기
  - 담당자는 담당 창고 이력만 보이고 담당 창고에만 등록 가능, 품목 비활성화 시 알림 해결, 해결된 알림 삭제, 축구공 삭제, 창고 정리 추천 수량 버그
  - master의 DAO·서비스 수정(HikariCP 등) 반영
- `deploy/wms/Dockerfile`: `WMS_REF` → `46d64a8`, 글꼴 클래스패스 복사
- 로컬 Docker로 같은 설정 빌드 후 Playwright로 확인 (전 화면 JS 오류 0)

- 2차 (`f1885e3`): 남은 차이 전수 점검 → 실시간 갱신(메인 카드·그래프, 품목 총재고, 구역 사용량), 품목 후보 자동 갱신,
  이동 화면 출발 창고(재고 있는 창고만), 입고 삭제 버튼 관리자만, 승인 화면 체크·입력 유지, 알림→승인 탭 바로 열기
- `deploy/wms/demo-data.sql`: 시드 날짜를 DB 만드는 날 기준으로 이동 + "데이터 초기화" 기준점 생성 (전엔 버튼이 동작 안 함)

**서버 반영 (사용자, 2026-12-12)**: `down -v` 후 재빌드 + 초기화 cron 등록. 확인 결과 모두 정상
- 컨테이너 db healthy · app Up, `admin`/`1234` 로그인, `/api/warehouse-map` 응답(새 버전)
- 최근 입고일 = 오늘, 가장 빠른 유통기한 ≥ 오늘, 정상 로트 400, 초기화 기준점 400
- 브라우저: 창고 배치도 창 열림, 유통기한 보기 색 섞여 나옴

**남은 것**: 없음 (WMS는 매일 04:00 시드로 되돌아가며 날짜도 그날 기준으로 다시 맞춰짐)

### 2026-12-12 · 서버 세션 (프로젝트 배치 · 제자리 배포)

**한 일**
- 6개 저장소(Dativus, Life-Coach, project02, merge-conflict, Jejari, Project01)를 읽고 메모리 예산을 짬 → 위 "프로젝트 배치"
- **제자리** `deploy/jejari/` (`fee29c4`, `016e6c2`): 팀 `compose.yaml` 위에 덧붙이는 방식. 팀 저장소는 `/home/dg/hub/jejari`에 정한 커밋(`58ba06a`)으로, 자동 pull 안 함
  - 앱 컨테이너화(화면 npm → gradle bootJar → JRE), Caddy는 내부 http만(HTTPS는 Cloudflare), DB·Kafka 포트 안 엶, 팀 모니터링 끔, 메모리 상한
  - `.env`는 서버에서 `make-env.sh`로 새로 생성 (팀 비밀값 안 가져옴)
  - 결과: 앱 11초 기동, health UP, `/actuator/prometheus` 404, 실제 메모리 합계 약 3.8GB (Oracle 2.5GB)
  - 방문자 IP: cloudflared → Docker 게이트웨이(.1) → caddy(.10) → 앱. `Cf-Connecting-Ip`로 실제 IP 확인함
- 서버 세션 push용 배포 키 (`b7a6734`)

**정한 것**
- 제자리는 팀 서버가 내려가서 내 서버에 **별도 데모**로. 팀원에게는 알리기만
- 제자리 시간표는 실제 KTX(공공데이터 TAGO). 위험 점수 모델·정합성 점검·매크로 실행기는 첫 배포에서 뺌
- Dativus는 홈서버에 올리지 않음 (커지는 프로젝트 + LLM → 오라클)

**실수 · 교훈**
- 꺼 둔 서비스(profiles)도 compose가 `${VAR:?}` 필수값을 검사함 → 쓰지 않는 값도 `.env`에 넣어야 함
- `useradd --system`은 홈 폴더를 안 만듦 → 앱의 `~/.jejari` 디스크 버퍼가 꺼짐. `--create-home` + 볼륨으로 고침

### 2026-12-12 · 서버 세션 (백업 설치)

**한 일**
- **백업 설치** (`infra/README.md` 2장, 사용자가 sudo 실행): `restic` 0.18.1 설치 → `install.sh`(스크립트 `/usr/local/sbin`, 타이머 켬)
  → 암호화 비밀번호 생성 → Cloudflare R2 버킷 `homelab-backup`(표준 클래스, 비공개) + 이 버킷 하나에만 개체 읽기·쓰기 토큰
  → `backup.env` 채움(`EXTRA_PATHS`=스펙 오디세이 `.env`, 디스코드 실패 알림) → `restic init` → 첫 백업 → **복구 시험 성공**
- 첫 백업: 덤프 20KB(압축), R2 저장 22KB, 10초. 운영 DB 중단 없음
- 백업 전 확인: 기존에 다른 백업은 없었음(crontab·cron.d·타이머). 디스코드는 기존 로그인 알림·Grafana와 별개로 백업 실패 알림만 추가

**정한 것**
- 코드는 GitHub이 원본이라 백업하지 않음. R2에는 서버에만 있는 것(DB, `.env`)만. 새 프로젝트는 `DB_TARGETS`·`EXTRA_PATHS`에 한 줄씩 추가
- 서버 세션에 다른 저장소를 한꺼번에 연결하지 않음. 배포할 때 필요한 것만
- R2 저장 클래스는 표준 (무료 10GB는 표준만, Infrequent Access는 읽기 요금)

**실수 · 교훈**
- R2 토큰을 처음에 일반 API 토큰 화면에서 만들려 함 → S3 키(액세스 키 ID·비밀 액세스 키)는 **R2 → API 토큰 관리**에서만 나온다
- 비밀 액세스 키를 저장하지 않고 화면을 닫아 토큰을 다시 만듦 → 완료 화면을 닫기 전에 저장
- `backup.env`를 nano에서 저장하지 않고 나가 `restic init` 실패 → 값은 숨기고 길이·형식만 보는 확인 명령으로 한 줄씩 점검

### 2026-12-12 · 클라우드 세션 (디자인 · 서버 점검)

**한 일**
- **사이트 디자인 정리** (`9c147b8`): 배경 색 덩어리 제거 → 옅은 단색 그라데이션, 유리·뉴모피즘 그림자 낮춤.
  배치: 대표 프로젝트 1열 · 그 밖의 작업 2열(공부 기록 카드 추가) · **포트폴리오**(타임라인, 기술 역량, 준비 중 2칸) · **서버**(구성도, 운영 상태 카드) 섹션 추가.
  보조 기능: 현재 섹션 표시 목차, 맨 위로, 본문 바로가기, 인쇄·PDF 스타일, 파비콘, 링크 미리보기(OG) 이미지, robots.txt, sitemap.xml
- **서버 점검 스크립트** `infra/inspect.sh` (`8082c20`): 읽기 전용, 비밀값 자동 가림
- **백업** `infra/backup/` (`8082c20`): 스펙 오디세이 DB 매일 03:30 덤프 → 서버 안 7일 + restic으로 R2 암호화 사본, 복구 시험 명령.
  여기(클라우드)서 실제 MySQL 8.4로 백업·업로드·복구 시험·실패 알림까지 확인. **서버에는 아직 설치 안 함**
- **서버 점검 결과**: SSH 키 로그인만·root 금지·비밀번호 로그인 꺼짐·sudo 비밀번호 필요·내부 서비스 전부 127.0.0.1·자동 보안 업데이트 켜짐 → 기본 보안 양호.
  개선점: 업데이트 23개(보안 4개) 대기, `X11Forwarding yes`, `MaxAuthTries 6`, ufw 꺼짐, cloudflared 지표 `*:20241`. SSH 공개키 3개는 사용자 확인 결과 모두 본인 것
- **WMS 데모 배포** — 원래 다른 세션 담당이었는데 점검 중 미배포를 발견하고 먼저 배포함. `.env` 생성, 빌드·실행, Cloudflare 경로 `wms.donggyun.app → http://localhost:8083` 추가.
  되돌리지 않고 [`deploy/wms/HANDOFF.md`](deploy/wms/HANDOFF.md)(`67f46a4`)에 상태를 남김
- **서버 세션 준비**: `CLAUDE.md`(서버 구조·작업 규칙·남은 할 일)와 `.claude/settings.json`(`.env`·`/etc/homelab`·SSH 키 읽기, sudo 실행 차단) (`7d292f8`, `4becb20`).
  서버에 Claude Code 설치·로그인, tmux `ops`에서 `claude remote-control --spawn=same-dir` 실행 → 앱에서 서버 세션 연결 확인 (`hostname`=homelab)

**정한 것**
- 서버 관리는 **필요할 때만 켜는** 서버 세션(Remote Control)으로 한다. 24시간 상주 안 함 (공개 데모 내용이 로그에 섞여 프롬프트 인젝션 위험, `.env` 노출 위험)
- sudo는 사람이 직접 실행. `NOPASSWD`는 쓰지 않음
- Dativus에 서버 제어 기능을 붙이지 않음 (보안이 더 약해짐). 하려면 읽기 전용 "서버 상태 Q&A"로
- 서버 설정·스크립트는 공개 저장소 `infra/`에 두되 비밀값은 서버 `/etc/homelab/`에만
- root로 도는 스크립트는 `install.sh`로 `/usr/local/sbin`에 복사해서 실행 (자동 pull되는 저장소 파일을 root가 바로 실행하지 않도록)
- 면접 기준 우선순위: 백업 → 업데이트·SSH → 포트폴리오(제자리 상세 페이지)

**실수 · 교훈**
- 다른 세션 담당인 WMS를 묻지 않고 배포까지 진행함 → 앞으로 담당이 불분명한 작업은 먼저 묻는다 (`CLAUDE.md` 규칙 4, 이 일지의 "진행 중인 세션" 표)
