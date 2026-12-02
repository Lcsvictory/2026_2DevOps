# 11주차



## Secret은 암호화가 아님
```
kubectl get secret guestbook-secret -o yaml
data:
  REDIS_PASSWORD: ZGV2b3BzMTIzNA==

kubectl get secret guestbook-secret -o jsonpath='{.data.REDIS_PASSWORD}' | base64 -d; echo
devops1234
```
- `ZGV2b3BzMTIzNA==`는 암호가 아니라 base64로 **표기만 바꾼것**. `base64 -d` 한줄이면 누구나 원래 비밀번호를 볼수있음.


## Redis 연결 → 무상태
```
kubectl apply -f guestbook/k8s/redis.yaml
kubectl apply -f guestbook/k8s/deployment.yaml   # envFrom으로 ConfigMap, Secret 주입
kubectl logs -l app=guestbook | grep Redis
[INFO] Redis 연결 성공: redis:6379
```
- replicas 4개로 늘리고 글 하나 남김. 어느 Pod가 응답해도 같은 글이 보임.
```
{"hostname":"guestbook-67999db89c-fqj2m","status":"ok"}
{"count":1,"entries":[{"message":"hello-redis","name":"claude",...}]}
{"hostname":"guestbook-67999db89c-wkcls","status":"ok"}
{"count":1,"entries":[{"message":"hello-redis","name":"claude",...}]}
```
- 10주차에 메모리 모드에서 글이 보였다 사라졌다 했던게 해결됨. 모든 Pod가 같은 Redis를 봄.




## Probe
| | 물어보는것 | 우리 앱 | 실패하면 |
|---|---|---|---|
| liveness | 살아있니? | `/healthz` | 컨테이너 **재시작** |
| readiness | 손님 받을 준비 됐니? | `/readyz` (Redis 안되면 503) | 서비스에서 **트래픽만 끊음** |


## readiness 실패 : Running인데 READY 0/1
```
kubectl scale deployment redis --replicas=0

kubectl get pods
NAME                        READY   STATUS    RESTARTS   AGE
guestbook-95cb846df-959hq   0/1     Running   0          43s
guestbook-95cb846df-l466r   0/1     Running   0          37s
guestbook-95cb846df-v8xpb   0/1     Running   0          43s
guestbook-95cb846df-xnjwm   0/1     Running   0          37s

/readyz → HTTP Error 503: SERVICE UNAVAILABLE
endpointslices ready → false false false false
```
- 앱은 살아있는데 Redis가 없어서 준비가 안됨. 재시작은 안하고 서비스 명단에서만 빠짐.
- Redis 다시 1개로 올리니까 아무것도 안해도 1/1로 돌아옴.

## liveness 실패 : RESTARTS 계속 증가
```
kubectl patch deployment guestbook -p '{"spec":{"template":{"spec":{"containers":[{"name":"web","livenessProbe":{"httpGet":{"path":"/devops","port":5000},"periodSeconds":5,"failureThreshold":2}}]}}}}'

kubectl get pods -l app=guestbook
NAME                         READY   STATUS    RESTARTS      AGE
guestbook-7966dd5cb9-cj44f   0/1     Running   3 (2s ago)    2m3s
guestbook-7966dd5cb9-mq28f   1/1     Running   2 (37s ago)   117s
guestbook-7966dd5cb9-qwfn5   0/1     Running   3 (2s ago)    2m3s
guestbook-7966dd5cb9-wrbd9   1/1     Running   2 (37s ago)   117s

kubectl describe pod guestbook-7966dd5cb9-wrbd9
Warning  Unhealthy  Liveness probe failed: HTTP probe failed with statuscode: 404
Normal   Killing    Container web failed liveness probe, will be restarted
```
- 없는 주소(/devops)를 물어보니 404. 멀쩡한 앱인데 계속 죽였다 살림.
- **probe 경로 잘못 쓰면 멀쩡한 앱도 계속 재시작함.**
- 원복은 `kubectl apply -f guestbook/k8s/deployment.yaml`

## 트러블슈팅
1. `kubectl get pods` : 일단 어떤 상태인지 봄. STATUS, READY, RESTARTS 세개만 보면 대충 감이 옴.
2. `kubectl describe pod <이름>` : 맨 아래 Events. 쿠버네티스가 왜 이렇게 했는지 적어둔 것.
3. `kubectl logs <이름>` : 앱이 직접 뱉은 에러. 
- 컨테이너가 시작도 못했으면(ImagePullBackOff, CreateContainerConfigError) 2단계에서 끝남. logs는 볼게 없음.

## 알게된것 : Redis도 Pod라 데이터가 날아감
- readiness 실험에서 Redis를 0개 → 1개로 했더니 새 Redis Pod가 생김.
- 그 뒤에 글 목록을 보니 `{"count":0,"entries":[]}`. 남겨둔 글이 사라짐.
- Redis에 볼륨을 안 붙였기 때문. Pod가 새로 태어나면 안의 데이터는 같이 사라짐.

## 알게된것 : apply는 replicas도 파일대로 돌려놓음
- `kubectl scale`로 4개 만든 상태에서 liveness 원복하려고 apply 했더니 2개로 줄어듦.
- 파일에 `replicas: 2`라고 적혀 있으니까. 파일이 우선임.
