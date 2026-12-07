# Docker Desktop Kubernetes 구매 시뮬레이터

압축을 푼 폴더에서 Windows PowerShell로 실행합니다. Docker Desktop의 Linux 컨테이너와 Kubernetes가 기동되어 있어야 합니다. 배포 대상 컨텍스트는 docker-desktop, 네임스페이스는 기본 default입니다. 로컬 빌드 이미지를 노드에서 읽을 수 있는 구성을 기본으로 합니다.

1. 기존 MySQL 서비스의 이름과 서비스 포트를 확인합니다.

kubectl --context docker-desktop get svc -A

기본값은 default/mysql의 서비스 포트 3306입니다. 예를 들어 3306:30100/TCP라면 그대로 사용합니다. 다른 서비스이면 k8s/deployment.yaml의 DB_HOST와 DB_PORT를 먼저 수정하세요.

2. 시뮬레이터를 빌드하고 배포합니다.

powershell -ExecutionPolicy Bypass -File .\deploy.ps1

기존 MySQL root 비밀번호(root1234)를 입력합니다. 스크립트가 cretec-sim-db Secret을 생성하고, initContainer가 SQL 두 파일을 실행합니다. 

3. 진행 상황을 확인합니다.

kubectl --context docker-desktop -n default logs deployment/cretec-sim -c initialize
kubectl --context docker-desktop -n default logs -f deployment/cretec-sim -c simulator

로그 창에서 Ctrl+C를 누르면 로그 보기만 끝납니다. 중지·재개는 아래 명령을 사용합니다.
중지:   kubectl --context docker-desktop -n default scale deployment/cretec-sim --replicas=0
재개: kubectl --context docker-desktop -n default scale deployment/cretec-sim --replicas=1


4. HeidiSQL에서 기존 MySQL에 접속해 확인합니다.

기본 주기는 10초, 가상 영업일 하루입니다. 수요·재고·발주 분석 예시는 SIMULATION.md에 있습니다. DB가 종료돼도 데이터가 유지되는지는 기존 MySQL의 볼륨 설정에 따릅니다.

## 배포 오류 확인

kubectl --context docker-desktop -n default get pods -l app=cretec-sim
kubectl --context docker-desktop -n default describe pods -l app=cretec-sim
kubectl --context docker-desktop -n default logs deployment/cretec-sim -c initialize

