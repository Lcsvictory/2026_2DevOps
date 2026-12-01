# 10주차

## 명령 대신 YAML 파일로 배포하기
```
guestbook/
└── k8s/
    ├── deployment.yaml
    └── service.yaml

kubectl apply -f guestbook/k8s/deployment.yaml
kubectl apply -f guestbook/k8s/service.yaml
```
- 9주차는 `kubectl create`로 손으로 만듦(명령형). 이번주는 원하는 상태를 파일에 쓰고 apply(선언형).
- 파일이니까 Git에 올려서 팀원과 공유, `git diff`로 뭐가 바뀌었는지 확인 가능.
- apply는 몇번을 해도 같은 결과(멱등성). 바뀐게 없으면 `unchanged`.

## Deployment → ReplicaSet → Pod
- Deployment는 사장, ReplicaSet은 매니저, Pod는 직원.
- 우리가 만드는건 Deployment 뿐. 나머지는 쿠버네티스가 알아서 만듦.
- template은 붕어빵 틀. 틀이 바뀌면(v1→v2) 새 ReplicaSet이 생김.

## 레이블 세 곳은 반드시 같아야함
```
deployment.yaml  selector.matchLabels   app: guestbook
deployment.yaml  template.metadata.labels   app: guestbook
service.yaml     selector   app: guestbook
```
- Deployment 쪽이 틀리면 apply 자체가 안됨.
- Service 쪽이 틀리면 에러는 없는데 접속이 안됨. `kubectl describe svc`의 Endpoints가 비어있음.

## Service는 대표번호
- Pod는 죽었다 살아나면 IP가 바뀜. 그래서 앞에 고정된 대표번호(Service)를 둠.
- 서비스 이름이 곧 주소임. 클러스터 안에서는 `http://guestbook`으로 접속 가능.
- 7주차에 nginx로 직접 만들었던 문지기 역할을 쿠버네티스가 알아서 해줌.
- 포트 세개
    - nodePort 30080 : 클러스터 바깥에서 들어오는 문
    - port 80 : 서비스의 문
    - targetPort 5000 : 컨테이너의 문 (app.py가 듣는곳)

## replicas 5개로 늘리기
```
kubectl scale deployment guestbook --replicas=5
kubectl get pods
```
![replicas 5](image.png)

## 서비스를 통과한 요청이 여러 Pod로 분배됨
```
kubectl run lb-check --rm -i --restart=Never --image=busybox:1.37 -- \
  sh -c 'for i in 1 2 3 4 5 6 7 8 9 10; do wget -q -T 3 -O- http://guestbook/healthz; echo; done'
```
- 로드밸런서 설정한거 없음. 서비스가 selector로 찾은 Pod들에게 알아서 나눠줌.
- hostname이 `w8cv2`, `lfcws`, `bvppg` 로 다 다름.
![load balancing](image-1.png)

## Pod 강제 삭제 → 자동으로 살아남
```
kubectl delete pod guestbook-6496c7b669-b94qx
kubectl get pods
```
- `b94qx`가 Terminating 되는 동안 `62g4k`가 새로 생김. 5개 유지.
![self healing](image-2.png)

## v1 → v2 롤링 업데이트
```
kubectl set image deployment/guestbook web=ghcr.io/lcsvictory/guestbook:v2
kubectl rollout status deployment/guestbook
kubectl get rs
```
- 새 Pod 하나 띄우고, 준비되면 옛 Pod 하나 내리고를 반복함. 서비스가 멈추지 않음.
- 새 ReplicaSet이 생기고 옛 ReplicaSet은 0개로 남겨둠 (롤백할때 씀).
![v2](image-3.png)

## 롤백
```
kubectl rollout undo deployment/guestbook --to-revision=1
kubectl annotate deployment/guestbook kubernetes.io/change-cause="v1: 롤백 완료" --overwrite
kubectl rollout history deployment/guestbook

REVISION  CHANGE-CAUSE
3         v2: 제목 변경
4         v2: 제목 변경
5         v1: 롤백 완료
```
- 다시 빌드하고 배포할 필요 없음. 0개로 남겨둔 옛 ReplicaSet을 다시 살린것임.
- 되돌리면 번호가 새로 붙음(1 → 5). 기록이 지워지지 않고 쌓임. git revert랑 비슷함.
- `rollout undo`는 **바로 직전 버전**으로 감. v1이 아닐수도 있음. 특정 버전으로 가려면 `--to-revision`.
![rollback](image-4.png)

## 막혔던것 1 : Running인데 접속이 안됨
```
kubectl logs -l app=guestbook
[INFO] 누가누가 왔다갔나 시작 — http://0.0.0.0:5002
```
- v2로 롤링 업데이트하고 Pod 2개 다 Running인데 브라우저에서 `ERR_CONNECTION_RESET`.
- 7주차에 Dockerfile에서 `PORT="5002"`로 바꿔놨었음. v1은 그 전에 빌드해서 5000, v2는 새로 빌드해서 5002.
- Service는 `targetPort: 5000`으로 보내는데 앱은 5002에서 듣고있으니 아무도 안 받음.
- **Running ≠ 요청을 받을 수 있는 상태.**
- deployment.yaml에서 PORT를 5000으로 고정해서 해결.
```
      containers:
      - name: web
        image: ghcr.io/lcsvictory/guestbook:v2
        env:
        - name: PORT
          value: "5000"
```

## 막혔던것 2 : 롤백했는데 v1이 아님
- `rollout undo`를 했더니 v1이 아니라 env 넣기 전의 망가진 v2(5002)로 돌아감.
- undo는 바로 직전 버전으로 가기 때문. `--to-revision=1`로 v1 지정해서 해결.
- annotate 할때 `kubernates.io` 라고 오타냄. `kubernetes.io`가 맞음. 오타나면 CHANGE-CAUSE에 안 나옴.

## minikube service는 켜둬야함
- Mac에서는 minikube가 도커 컨테이너 안에 있어서 바로 접속 못함. `minikube service guestbook`이 터널 역할.
- 터미널 닫으면 접속 끊김. 그래도 Pod랑 Service는 계속 살아있음. 다시 실행하면 포트번호는 바뀜.

## set image vs apply
- `kubectl set image` : 빠르지만 파일에는 v1이 그대로 남음. 나중에 누가 apply하면 예전 버전으로 돌아감.
- 파일 수정 후 `kubectl apply` : Git에 기록이 남음. 실무는 이쪽.
