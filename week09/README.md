# 9주차

## minikube로 노트북 안에 클러스터 만들기
```
brew install minikube
minikube start --driver=docker   # 도커 데스크톱 켜고 실행
kubectl get nodes
```
- 사용한 도구 : minikube
- kubectl은 리모컨, minikube는 TV. 둘 다 있어야함.
- minikube는 클러스터 켜고 끄는 용도. 클러스터 안을 보는건 전부 kubectl임.

## 명령형 vs 선언형
- 명령형 : "이렇게 해라" → `docker run` 세번. 죽으면 내가 다시 run 해야함.
- 선언형 : "이런 상태를 원한다" → `replicas: 3`. 죽으면 쿠버네티스가 알아서 살림.
- 자동차에서 엑셀을 밟는것과 같음. 엑셀을 밟으면 엔진의 회전수를 고려하거나 연료 분사량을 고민하지 않아도 됨.

## kubectl run vs kubectl create deployment (자가 치유)
```
kubectl run mynginx --image=nginx
kubectl delete pod mynginx          # 지우면 그대로 사라짐

kubectl create deployment mynginx --image=nginx --replicas=3
kubectl delete pod <pod 이름>        # 지워도 새 Pod가 바로 생김
kubectl get pods -w                 # 실시간 관찰
```
- run은 Pod 하나만 만드는것. 지켜보는 주체가 없음.
- deployment는 "3개 있어야해" 라고 선언한것. 하나 지우면 다시 3개로 맞춰줌.
- 새로 생긴 Pod는 이름 끝이 다름. 살린게 아니라 새로 만든것임. **Pod 안 데이터는 사라짐.**
- Pod 이름 = `Deployment이름-ReplicaSet해시-랜덤5글자`

## 내 방명록 이미지 띄우기
```
kubectl create deployment guestbook --image=ghcr.io/lcsvictory/guestbook:v1
kubectl port-forward deployment/guestbook 8080:5000
```

## 막혔던것 : ImagePullBackOff
```
kubectl get pods
NAME                         READY   STATUS             RESTARTS   AGE
guestbook-5d9c5c9fbd-vvpgt   0/1     ImagePullBackOff   0          12h

kubectl describe pod -l app=guestbook
Image:  ghcr.io/lcsvictory/guectbook:v1    # guestbook 오타...
```
- ghcr에 이미지도 잘 올라가 있었고, `minikube image load`도 성공했는데 계속 실패함.
- describe로 보니 이미지 이름을 **guectbook** 으로 오타냄. 없는 이미지를 12시간동안 받으려고 했음.
- deployment 지우고 다시 만들어서 해결.
```
kubectl delete deployment guestbook
kubectl create deployment guestbook --image=ghcr.io/lcsvictory/guestbook:v1
```
- 막히면 `get pods` → `describe pod`(맨 아래 Events) → `logs` 순서로 보자.

## minikube image load
```
docker pull ghcr.io/lcsvictory/guestbook:v1
minikube image load ghcr.io/lcsvictory/guestbook:v1
```
- minikube는 자기만의 이미지 창고가 따로 있음. 내 Mac에 있는 이미지를 모름.
- minikube가 ghcr에서 직접 못 받을때, Mac에서 받아서 minikube 안으로 복사해주는 우회 방법.
