#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# O tini repassa os sinais ao grupo. A saída deste supervisor encerra a demo inteira.
rm -f /tmp/bora-ready
GOMAXPROCS=1 GOMEMLIMIT=24MiB caddy run --config /app/Caddyfile --adapter caddyfile &
proxy=$!
postgres -k /tmp -h 127.0.0.1 -c shared_buffers=12MB -c max_connections=16 -c synchronous_commit=off \
  -c work_mem=1MB -c maintenance_work_mem=12MB -c jit=off -c max_parallel_workers=0 &
database=$!

wait_for() {
  local seconds=$1
  shift
  local pid deadline=$((SECONDS + seconds))
  until "$@" >/dev/null 2>&1; do
    for pid in "$proxy" "$database" ${api:+"$api"} ${simulator:+"$simulator"}; do
      kill -0 "$pid" || exit 1
    done
    if ((SECONDS >= deadline)); then
      echo "Tempo esgotado ao iniciar a demonstração." >&2
      exit 1
    fi
    sleep 2
  done
}
wait_for 60 pg_isready -d bora

secret() { od -An -N32 -tx1 /dev/urandom | tr -d ' \n'; }
password=$(secret)
sim_key=$(secret)
psql -v ON_ERROR_STOP=1 -d bora <<< "ALTER ROLE bora PASSWORD '$password';"
jvm=(-XX:ActiveProcessorCount=1 -XX:+UseSerialGC -XX:TieredStopAtLevel=1 -Xss512k -XX:+ExitOnOutOfMemoryError)

# Deixar espaço para os visitantes enquanto o simulador grava posições e o
# agendador procura entregadores. A frequência de gravação de GPS é preservada.
SERVER_ADDRESS=127.0.0.1 SERVER_FORWARD_HEADERS_STRATEGY=native \
  SPRING_DATASOURCE_HIKARI_MAXIMUMPOOLSIZE=7 \
  SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:5432/bora \
  SPRING_DATASOURCE_USERNAME=bora SPRING_DATASOURCE_PASSWORD="$password" \
  BORA_SESSION_SECURE=true BORA_CONFIRMATION_SECRET="$(secret)" BORA_SIMULATOR_KEY="$sim_key" \
  BORA_GRAPH_ROOT=/app/graph BORA_DISPATCH_REQUIRE_ACTIVATION=false \
  java "${jvm[@]}" -Xms64m -Xmx160m -XX:MaxDirectMemorySize=24m -XX:AOTCache=api.aot \
  -Dbora.dispatch.delay-ms=1800 -Dbora.dispatch.expiry-delay-ms=2000 \
  -Dbora.fulfillment.reconcile-delay-ms=3000 -Dbora.realtime.tick-ms=1200 -jar api.jar &
api=$!
wait_for 360 curl -fsS --max-time 5 http://127.0.0.1:8080/actuator/health/readiness

BORA_API_URL=http://127.0.0.1:8080 BORA_SIMULATOR_INTERNAL_HTTP=true BORA_SIMULATOR_KEY="$sim_key" \
  SIM_COURIER_COUNT=${SIM_COURIER_COUNT:-4} SIM_STORE_COUNT=${SIM_STORE_COUNT:-2} \
  java "${jvm[@]}" -Xms16m -Xmx40m -XX:MaxDirectMemorySize=12m -jar /app/simulator.jar &
simulator=$!
unset password sim_key
wait_for 120 curl -fsS --max-time 5 http://127.0.0.1:8090/health
touch /tmp/bora-ready
echo "Demonstração pronta em ${SECONDS}s."
wait -n "$database" "$proxy" "$api" "$simulator" || true
echo "Um componente encerrou. Reinicie a demonstração." >&2
exit 1
