#!/usr/bin/env bash
set -Eeuo pipefail

infra_dir="$(cd "$(dirname "$0")/.." && pwd)"
work_dir="$(dirname "$infra_dir")"

if [[ $# -eq 0 ]]; then
  projects=(thingcoding_main thingcoding_manage)
else
  projects=()
  for service in "$@"; do
    case "$service" in
      main) projects+=(thingcoding_main) ;;
      admin) projects+=(thingcoding_manage) ;;
      *)
        echo "오류: 지원하지 않는 서비스입니다: $service (main 또는 admin)" >&2
        exit 1
        ;;
    esac
  done
fi

for project in "${projects[@]}"; do
  project_dir="$work_dir/$project"
  if [[ ! -f "$project_dir/pom.xml" ]]; then
    echo "오류: $project_dir/pom.xml을 찾을 수 없습니다." >&2
    exit 1
  fi

  echo "빌드 중: $project"
  docker run --rm \
    -e MAVEN_OPTS="-Xms128m -Xmx384m -XX:+UseSerialGC" \
    -v "$project_dir:/workspace" \
    -v thingcoding_maven_cache:/root/.m2 \
    -w /workspace \
    maven:3.8.8-eclipse-temurin-8 \
    mvn -B -DskipTests clean package
done
