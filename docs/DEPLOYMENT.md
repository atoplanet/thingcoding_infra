# Oracle Linux 배포 가이드

## 사전 조건

- Docker와 Docker Compose 플러그인이 설치되어 있어야 합니다.
- 세 저장소가 `/home/opc/work` 아래에 나란히 있어야 합니다.
- `thing.qook.io`, `thingcoding.qook.io`, `thing-admin.qook.io`의 A 레코드가 서버 공인 IP를 가리켜야 합니다.
- OCI 보안 목록 또는 NSG와 Oracle Linux 방화벽에서 TCP 80, 443을 허용해야 합니다.
- Oracle Wallet과 `.env` 설정을 완료해야 합니다.

## 최초 배포

```bash
cd /home/opc/work/thingcoding_infra
cp .env.example .env
vi .env
chmod +x scripts/*.sh
./scripts/init-ssl.sh
```

스크립트는 다음 순서로 동작합니다.

1. 환경변수와 Wallet 파일을 검사합니다.
2. 두 Spring Boot 프로젝트를 Maven 컨테이너에서 순차 빌드합니다.
3. 임시 HTTP Nginx를 실행합니다.
4. 세 도메인을 포함한 Let's Encrypt 인증서를 발급합니다.
5. HTTPS Nginx 설정으로 교체하고 Certbot 자동 갱신을 시작합니다.

## 일반 재배포

### Arduino 컴파일 작업 경로

`STATIC_RESOURCE_PATH=/home/opc/work/static_resource`일 때 호스트의
`/home/opc/work/static_resource/compileTmp`가 main 컨테이너의 `/compileTmp`에 연결됩니다.
Compose의 `COMPILER_WORKSPACE=/compileTmp/`와 애플리케이션 설정이 이 마운트를 사용합니다.

`Can't open sketch: main file missing from sketch: .../test1/test1.ino` 오류는
스케치 폴더와 `.ino` 이름이 일치하지 않을 때 발생합니다. 수정된 main은
`/compileTmp/dest/<요청 UUID>/thing1/thing1.ino`를 생성합니다.
폴더 마운트만 바꾸거나 컨테이너를 재시작하면 기존 JAR의 코드가 남으므로,
최신 소스를 반영한 뒤 JAR 및 이미지를 다시 빌드해야 합니다.

```bash
mkdir -p /home/opc/work/static_resource/compileTmp
cd /home/opc/work/thingcoding_infra
bash scripts/deploy-service.sh main
bash scripts/check-arduino.sh
```

점검 스크립트는 실제 마운트 경로를 표시하고 컨테이너 안에서 임시 Uno 스케치를
컴파일·바이너리 추출한 뒤 자신이 만든 임시 폴더만 정리합니다. USB 장치는 사용하지 않습니다.
전체 구조 및 Web Serial/레거시 경로 설명은 main 저장소의
`ARDUINO_IMPLEMENTATION_SPEC_KO.md`를 참고하세요.

두 애플리케이션을 모두 다시 빌드하고 배포할 때 실행합니다.

```bash
cd /home/opc/work/thingcoding_infra
./scripts/deploy.sh
```

## Git 소스 업데이트 후 재배포

### 배포 전 공통 확인

서버에서 수정한 파일이 있으면 `git pull`이 중단될 수 있으므로 먼저 상태를 확인합니다. 서버에서 애플리케이션 소스를 직접 수정하지 않는 운영 방식을 권장합니다.

```bash
git status --short
git branch --show-current
```

변경사항이 없다면 현재 브랜치의 원격 변경만 fast-forward 방식으로 받습니다.

```bash
git pull --ff-only
```

`--ff-only`는 서버에서 별도 커밋이 생겼을 때 자동 병합하지 않고 중단하므로 의도하지 않은 운영 서버 병합을 방지합니다. 로컬 변경이 있다는 오류가 나오면 덮어쓰지 말고 `git diff`로 내용을 먼저 확인하세요.

### main 소스만 업데이트

`thingcoding_main`의 최신 소스를 받은 다음 인프라의 단일 서비스 배포 스크립트를 실행합니다.

```bash
cd /home/opc/work/thingcoding_main
git status --short
git pull --ff-only

cd /home/opc/work/thingcoding_infra
./scripts/deploy-service.sh main
```

이 과정은 main JAR와 이미지만 다시 만들고 `main` 컨테이너만 교체합니다. `admin`, `certbot`은 재시작하지 않습니다. main 교체 중에는 `thing.qook.io`와 `thingcoding.qook.io`에서 잠시 502가 발생할 수 있습니다.

배포 확인:

```bash
docker compose ps main
docker compose logs -f --tail=200 main
curl -I https://thing.qook.io
curl -I https://thingcoding.qook.io
```

### admin 소스만 업데이트

저장소 이름은 `thingcoding_manage`, Compose 서비스와 컨테이너 이름은 `admin`입니다.

```bash
cd /home/opc/work/thingcoding_manage
git status --short
git pull --ff-only

cd /home/opc/work/thingcoding_infra
./scripts/deploy-service.sh admin
```

이 과정은 admin JAR와 이미지만 다시 만들고 `admin` 컨테이너만 교체합니다. main 서비스에는 영향을 주지 않습니다.

배포 확인:

```bash
docker compose ps admin
docker compose logs -f --tail=200 admin
curl -I https://thing-admin.qook.io
```

### 두 앱을 모두 업데이트

```bash
cd /home/opc/work/thingcoding_main
git status --short
git pull --ff-only

cd /home/opc/work/thingcoding_manage
git status --short
git pull --ff-only

cd /home/opc/work/thingcoding_infra
./scripts/deploy.sh
```

### 인프라 저장소도 변경된 경우

인프라부터 최신 상태로 받은 뒤 앱 소스를 받고 배포합니다. `.env`, Wallet, 인증서는 Git 제외 대상이므로 정상적인 pull로 삭제되지 않습니다.

```bash
cd /home/opc/work/thingcoding_infra
git status --short
git pull --ff-only
chmod +x scripts/*.sh

cd /home/opc/work/thingcoding_main
git pull --ff-only

cd /home/opc/work/thingcoding_manage
git pull --ff-only

cd /home/opc/work/thingcoding_infra
./scripts/deploy.sh
```

스크립트 실행은 `sh ./scripts/deploy.sh`가 아니라 `./scripts/deploy.sh` 또는 `bash ./scripts/deploy.sh` 형식을 사용합니다. 스크립트는 Bash 전용 문법을 사용합니다.

## 컨테이너 하나만 재시작

코드나 설정을 바꾸지 않고 특정 서비스만 다시 실행할 때 사용합니다. 아래 명령 중 필요한 하나만 실행하세요.

```bash
cd /home/opc/work/thingcoding_infra

# 메인 웹만 재시작
docker compose restart main

# 관리자 웹만 재시작
docker compose restart admin

# Nginx만 재시작
docker compose restart nginx

# 인증서 자동 갱신 서비스만 재시작
docker compose restart certbot
```

선택한 컨테이너만 재시작하며 나머지 컨테이너는 그대로 실행됩니다. `main` 재시작 중에는 두 메인 도메인, `admin` 재시작 중에는 관리자 도메인 접속이 잠시 끊기거나 502 응답이 발생할 수 있습니다. `nginx` 재시작은 세 도메인 모두에 잠시 영향을 줍니다.

관리자 웹 재시작 후 상태와 로그를 확인하는 예시:

```bash
docker compose ps admin
docker compose logs -f --tail=100 admin
```

로그 확인을 마칠 때 `Ctrl+C`를 눌러도 컨테이너는 종료되지 않습니다. 컨테이너가 실행 중이라는 표시만으로 앱 준비가 완료된 것은 아니므로 해당 웹 접속도 확인하세요.

### 재시작과 설정 반영의 차이

`restart`는 기존 컨테이너를 다시 실행할 뿐, 변경한 `.env`나 Compose 설정을 반영하거나 이미지를 새로 빌드하지 않습니다.

관리자 웹의 환경변수 또는 메모리 설정만 변경했다면 다음처럼 해당 컨테이너를 재생성합니다.

```bash
docker compose up -d --no-deps --force-recreate admin
```

메인 웹은 위 명령의 `admin`을 `main`으로 변경합니다. 컨테이너 재생성 후에는 Nginx가 새 컨테이너 IP를 사용하도록 설정을 검사하고 다시 읽습니다.

```bash
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
```

Java 코드가 변경됐다면 JAR와 Docker 이미지 재빌드가 필요합니다. 한 앱만 변경했다면 `./scripts/deploy-service.sh main` 또는 `./scripts/deploy-service.sh admin`을 사용하고, 두 앱이 모두 변경됐다면 `./scripts/deploy.sh`를 사용합니다.

## 확인 명령

```bash
docker compose ps
docker compose logs -f --tail=200 main admin nginx certbot
curl -I http://thing.qook.io
curl -I https://thing.qook.io
curl -I https://thingcoding.qook.io
curl -I https://thing-admin.qook.io
```

HTTP 요청은 `301`과 HTTPS 주소를 반환해야 합니다. HTTPS 요청은 애플리케이션 응답을 반환해야 합니다.

## 문제 해결

### 인증서가 있는데 없다고 표시되는 경우

Certbot이 생성한 `live`와 `archive` 디렉터리는 root 소유여서 `opc`의 일반 파일 검사가 실패할 수 있습니다. `deploy.sh`는 `sudo test -f`로 인증서를 확인하며, sudo 인증 실패는 별도 오류로 안내합니다. 배포 전체를 sudo로 실행할 필요는 없습니다.

```bash
sudo test -f certbot/conf/live/thing.qook.io/fullchain.pem && echo "인증서 존재"
```

인증서가 존재하면 재발급하거나 개인키 권한을 완화하지 말고, 수정된 배포 스크립트로 재시도합니다.

### 기타 점검

인증서 발급 실패 시 DNS와 80 포트부터 확인합니다.

```bash
getent hosts thing.qook.io thingcoding.qook.io thing-admin.qook.io
sudo firewall-cmd --list-ports
docker compose logs nginx
```

DB 연결 실패 시 다음 항목을 확인합니다.

- `.env`의 사용자명과 비밀번호
- `ORACLE_SERVICE_NAME`이 `tnsnames.ora`에 존재하는지
- Wallet 파일 권한 및 경로
- 서버에서 Oracle Cloud DB로 나가는 HTTPS/TCPS 연결이 허용되는지

메모리가 부족하면 `free -h`, `docker stats`로 확인합니다. 빌드는 순차 실행됩니다. 주 서비스인 `main`은 최대 힙 320MB와 컨테이너 상한 500MB, 사용 빈도가 낮은 `admin`은 최대 힙 128MB와 컨테이너 상한 256MB입니다. 나머지 메모리는 OS, Docker, Nginx 및 Certbot이 사용합니다.
