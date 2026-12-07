#!/usr/bin/env bash
# SQL course lab helper (macOS, Linux, WSL, Git Bash).
#   ./lab.sh up
#   ./lab.sh check my-answers/week-01.sql
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_URL="http://localhost:${LAB_PORT:-8080}"

compose() { docker compose --project-directory "$ROOT" -f "$ROOT/docker-compose.yml" "$@"; }
lab_cli() { compose exec -T lab node src/cli.js "$@"; }

course_path() {
  local dir full
  [ -f "$1" ] || { echo "No such file: $1" >&2; exit 2; }
  dir="$(cd "$(dirname "$1")" && pwd)"
  full="$dir/$(basename "$1")"
  case "$full" in
    "$ROOT"/*) echo "/course/${full#"$ROOT"/}" ;;
    *) echo "The file must be inside this repository ($ROOT), e.g. my-answers/week-01.sql" >&2; exit 2 ;;
  esac
}

wait_lab() {
  printf 'Waiting for the lab to become ready'
  for _ in $(seq 1 60); do
    if curl -fsS "http://127.0.0.1:${LAB_PORT:-8080}/api/health" 2>/dev/null | grep -q '"database":true'; then echo; return 0; fi
    printf '.'
    sleep 2
  done
  echo
  echo "The lab did not become ready. Inspect it with: ./lab.sh logs" >&2
  return 1
}

usage() {
  cat <<'EOF'
Usage: ./lab.sh <command>

  up                 build and start the database and the lab, then print the URL
  open               open the lab in your browser
  down               stop everything (your data is kept)
  status | logs      container status / follow the lab logs
  psql               open a psql shell on the practice database (as postgres)
  session            open a psql shell as the learner (Week 07 uses two at once)
  reset              restore the original ShopSphere data (fast, keeps containers running)
  wipe               stop and delete the data volume (next "up" reloads from scratch)
  bigdata            build the Week 06 performance dataset (schema perf, ~3 million rows)
  list [week]        list the auto-checked tasks
  check <file>       grade an answers file, e.g. my-answers/week-01.sql
  selftest           verify every reference solution passes its own check
  test               run the lab's unit tests
EOF
}

cmd="${1:-help}"
[ $# -gt 0 ] && shift

case "$cmd" in
  up)       compose up -d --build && wait_lab && echo "SQL Lab is ready: $LAB_URL" ;;
  down)     compose down ;;
  open)     (command -v xdg-open >/dev/null && xdg-open "$LAB_URL") || open "$LAB_URL" ;;
  status)   compose ps ;;
  logs)     compose logs -f --tail 100 lab ;;
  psql)     docker exec -it sql-practice-db psql -U postgres -d sql_practice ;;
  session)  docker exec -it sql-practice-db psql -U learner -d sql_practice ;;
  reset)    lab_cli reset ;;
  wipe)     compose down -v && echo 'Data volume removed. Run ./lab.sh up to start fresh.' ;;
  bigdata)
    # As the learner role (local socket) so it owns the perf schema, and without the lab's 10 s limit.
    echo 'Building the perf schema (about 3 million rows, usually under a minute)...'
    docker exec -i sql-practice-db psql -U learner -d sql_practice -v ON_ERROR_STOP=1 -q -P pager=off \
      < "$ROOT/datasets/03-large-dataset.sql" ;;
  list)     lab_cli list "$@" ;;
  check)
    [ $# -ge 1 ] || { echo 'Usage: ./lab.sh check <answers.sql> [--week NN]' >&2; exit 2; }
    file="$(course_path "$1")"; shift
    lab_cli check "$file" "$@" ;;
  selftest) lab_cli selftest ;;
  test)     compose run --rm --no-deps -v "$ROOT/lab/test:/app/test:ro" lab node --test 'test/*.test.js' ;;
  *)        usage ;;
esac
