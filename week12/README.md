# 12주차

## CI / CD
- CI (지속적 통합) : 코드를 합칠때마다 자동으로 검사 → 테스트 → 빌드. 오류를 일찍 발견하는게 목적.
- CD (지속적 제공/배포) : CI 통과한 결과물을 배포까지. 다음주 ArgoCD.
- 지금까지는 코드 수정 → `docker build` → `docker push` → `kubectl set image`를 손으로 했음. 하루 10번 배포면 40번 입력. 로봇한테 맡기자.

## 워크플로 구조
```
.github/workflows/build.yml   # 파일 하나 = 워크플로 하나 (반드시 저장소 루트)

on:        언제 (push, pull_request, workflow_dispatch)
jobs:      작업 단위. 매번 깨끗한 새 서버에서 시작
runs-on:   어디서 (ubuntu-latest = 깃허브가 빌려주는 서버)
steps:     순서대로 실행. uses = 남이 만든 액션, run = 내 명령
```
- 성공/실패는 **종료 코드**로만 판단. 0이면 초록✓, 아니면 빨간X. 실패하면 아래 단계는 전부 건너뜀.
- 우리 순서 : 코드 검사(ruff) → 앱 테스트(unittest) → 이미지 빌드 → ghcr.io 푸시. 싸고 빠른것부터.
- PR에서는 검사 + 빌드만. main에 머지된 뒤에만 이미지 푸시.
- `${{ secrets.GITHUB_TOKEN }}` : 깃허브가 실행마다 자동으로 주는 임시 열쇠. 시크릿 따로 안 만들어도 됨.

## 테스트 코드 vs 워크플로
- `guestbook/tests/test_app.py` : **무엇이** 올바른 동작인지 (시험 문제와 정답)
- `.github/workflows/build.yml` : **언제, 어디서, 어떻게** 검사할지 (시험 감독)
- 파일, 함수 이름이 `test`로 시작해야 테스트로 인식함.
```
python -m unittest discover -s tests -v
test_add_and_read (test_app.GuestbookTest.test_add_and_read) ... ok
test_health (test_app.GuestbookTest.test_health) ... ok
Ran 2 tests in 0.015s
OK
```

## 실습 1 : PR → 머지 → 이미지 자동 생성
```
PR #5 (pull_request)  ✓ build in 58s     # 검사 + 빌드만
main  (push)          ✓ build in 1m27s   # 검사 + 빌드 + 푸시
```
- 나는 `docker build`, `docker push` 안함. git push, PR, 머지만 함.
- ghcr.io에 `guestbook:9568a16`, `latest` 태그로 올라감. 9568a16 = 머지된 커밋 해시.
```
kubectl set image deployment/guestbook web=ghcr.io/lcsvictory/guestbook:9568a16
<h1>New 방명록 (k8s) new</h1>
```
- latest는 계속 덮어써져서 어제 버전이 뭐였는지 모름. 커밋 해시로 태그하면 "이 이미지는 이 커밋으로 만들었다"를 알수있음.
- 6주차에 CLI로 올린 guestbook 패키지는 레포와 연결이 안되어있어서 Package settings > Manage Actions access에서 이 레포를 Write로 추가해야 했음.

## 실습 2 : 빨간X → 초록✓
| | 문법 오류 | 린트 | 테스트 |
|---|---|---|---|
| 넣은것 | `def broken(:` | `print(APP_TITL)` | `/healthz`를 500으로 |
| 묻는것 | 파이썬이 읽을수 있나? | 읽히는데 버그 가능성? | 의도대로 동작하나? |
| 코드 실행 | X | X | O |
| 멈춘 단계 | 코드 검사 (Lint) | 코드 검사 (Lint) | 앱 동작 테스트 |

**문법 오류**
```
136 | def broken(:
invalid-syntax: unexpected EOF while parsing
   --> app.py:136:14
Found 2 errors.
##[error]Process completed with exit code 1.
```

**린트 : compileall은 통과, ruff는 잡음**
```
python3 -m compileall guestbook/app.py
compileall exit=0                       # 파이썬 문법으론 문제없음

89 |     print(APP_TITL)
   |           ^^^^^^^^
Found 1 error.                          # 정의 안된 이름 → 배포됐으면 첫 화면에서 500 에러
```

**테스트 : 린트는 통과, 테스트가 잡음**
```
test_health (test_app.GuestbookTest.test_health) ... FAIL
AssertionError: 500 != 200
FAILED (failures=1)
```
- 이대로 배포됐으면 liveness probe가 계속 실패해서 재시작 반복했을것 (11주차).
- 테스트 통과 ≠ 버그 없음. 테스트한 부분만 보장함.
- 로그는 **맨 아래부터 위로** 읽기. exit code → 파일:줄:칸 → 원인.

## 실습 2-4 : main 브랜치 보호 (Ruleset)
- Require a pull request + Require status checks (build)
```
git push origin main
 ! [remote rejected] main -> main (push declined due to repository rule violations)
```
- 이제 main에 직접 push 불가. README 하나 올리는것도 브랜치 → PR → 머지.

## 실습 2-5 : 깨진 코드 PR은 머지 불가
```
gh pr merge 7 --squash
X Pull request #7 is not mergeable: the base branch policy prohibits the merge.
mergeStateStatus: BLOCKED
```
- 고쳐서 push → 초록✓ → `CLEAN` → 머지됨.
- CI 검사 실패와 머지 차단은 다른 기능. CI는 알려주기만 하고, 막는건 브랜치 보호 규칙임.
- **CI의 진짜 가치는 빌드가 아니라 main을 지키는것.**

## 알게된것 : 깃허브 계정이 두개
- 이 맥의 `gh` 활성 계정이 회사 계정(cslee2002)이라 push가 403.
- `gh auth switch --user Lcsvictory`로 바꾸거나, Lcsvictory 토큰으로 push해야함.
