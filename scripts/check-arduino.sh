#!/usr/bin/env bash
# Validate the running container's writable compiler mount and real AVR toolchain.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

container_id="$(docker compose ps -q main)"
if [[ -z "$container_id" ]]; then
  echo "오류: main 컨테이너가 실행 중이지 않습니다." >&2
  exit 1
fi
echo "컴파일 작업 디렉터리 마운트:"
docker inspect --format '{{range .Mounts}}{{if eq .Destination "/compileTmp"}}{{.Source}} -> {{.Destination}} (writable={{.RW}}){{end}}{{end}}' "$container_id"

docker compose exec -T main sh -eu <<'CONTAINER'
workspace="${COMPILER_WORKSPACE:-/compileTmp/}"
cli="${COMPILER_CLI:-/opt/arduino-cli/arduino-cli}"
cli_config="${COMPILER_CLI_CONFIG:-/home/opc/work/arduino-cli-data}"
objcopy="${COMPILER_OBJCOPY:-/usr/bin/avr-objcopy}"
test -d "$workspace" && test -w "$workspace" || {
  echo "컴파일 경로가 없거나 쓰기 불가: $workspace" >&2
  exit 1
}
test -x "$cli" && test -x "$objcopy" || {
  echo "Arduino CLI 또는 avr-objcopy 실행 파일을 확인하세요." >&2
  exit 1
}
probe="$(mktemp -d "${workspace%/}/arduino-check.XXXXXX")"
trap 'rm -rf -- "$probe"' EXIT
mkdir "$probe/thing1"
printf 'void setup() {}\nvoid loop() {}\n' > "$probe/thing1/thing1.ino"
"$cli" version
"$cli" --config-dir "$cli_config" core list
"$cli" --config-dir "$cli_config" compile --fqbn arduino:avr:uno \
  --build-path "$probe/build" "$probe/thing1/thing1.ino"
"$objcopy" -O binary -j .text -j .data "$probe/build/thing1.ino.elf" "$probe/thing1.bin"
test -s "$probe/thing1.bin"
echo "정상: /compileTmp 쓰기, Uno 컴파일 및 플래시 바이너리 추출 완료"
CONTAINER
