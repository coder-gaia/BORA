# Uma imagem descartável para a demonstração. O grafo é calculado durante o build.
FROM eclipse-temurin:25.0.4.1_1-jdk-noble AS java-build
RUN apt-get update && apt-get install --yes --no-install-recommends unzip
WORKDIR /workspace
COPY .mvn .mvn
COPY mvnw pom.xml ./
COPY apps/api/pom.xml apps/api/pom.xml
COPY apps/simulator/pom.xml apps/simulator/pom.xml
COPY apps/api/src apps/api/src
COPY apps/simulator/src apps/simulator/src
COPY infra/osm/data infra/osm/data
RUN chmod +x mvnw && ./mvnw --batch-mode --no-transfer-progress package -Dmaven.test.skip=true
RUN java -Xmx1024m -jar apps/api/target/bora-api.jar --routing-import --graph-root /graph

FROM node:24.22.0-bookworm-slim AS web-build
WORKDIR /app
COPY apps/web/package.json apps/web/package-lock.json ./
RUN npm ci
COPY apps/web/ ./
RUN npm run build

FROM caddy:2.11.7-alpine@sha256:d8542f48d34a9cf4e4c11a478865229840e87e4c96ea3f439101f31a5d35f75f AS proxy
# Copiar só os bytes evita herdar CAP_NET_BIND_SERVICE do binário oficial.
# Na porta 10000 o Caddy pode iniciar sem privilégios extras no Render.
RUN cat /usr/bin/caddy > /tmp/caddy && chmod 0755 /tmp/caddy

FROM eclipse-temurin:25.0.4.1_1-jre-noble AS jre
# Instalar o servidor e a extensão do mesmo catálogo PGDG para manter a ABI compatível.
FROM postgres:18-trixie AS runtime
RUN apt-get update && apt-get install --yes --no-install-recommends \
    postgresql-18 postgresql-18-postgis-3 postgresql-18-postgis-3-scripts curl tini \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -o postgres -g postgres -m 0700 /opt/pgdata
ENV PGDATA=/opt/pgdata PGHOST=/tmp PATH=/opt/java/openjdk/bin:$PATH
USER postgres
# Apenas o esquema espacial. Sessões, credenciais e dados da demo nascem na partida.
RUN initdb --auth-local=trust --auth-host=scram-sha-256 --locale=C.UTF-8 --encoding=UTF8 \
    && pg_ctl -o "-k /tmp -c listen_addresses=''" -w start \
    && createuser bora && createdb -O bora bora \
    && psql -v ON_ERROR_STOP=1 -d bora -c 'CREATE EXTENSION postgis' \
    && pg_ctl -m fast -w stop
COPY --from=jre /opt/java/openjdk /opt/java/openjdk
WORKDIR /app
COPY --from=java-build /graph /app/graph

# Treinar o cache de classes do Java 25 com o mesmo runtime. O banco de treino
# e seus dados ficam nesta etapa. A imagem final recebe apenas a aplicação e o cache.
FROM runtime AS training
COPY --from=java-build /workspace/apps/api/target/bora-api.jar /tmp/api.jar
RUN java -Djarmode=tools -jar /tmp/api.jar extract --destination /tmp/application \
    && cd /tmp/application && pg_ctl -o "-k /tmp -h 127.0.0.1" -w start \
    && export SPRING_DATASOURCE_PASSWORD="$(cat /proc/sys/kernel/random/uuid)" \
    && psql -v ON_ERROR_STOP=1 -d bora -c "ALTER ROLE bora PASSWORD '$SPRING_DATASOURCE_PASSWORD'" \
    && BORA_GRAPH_ROOT=/app/graph BORA_DISPATCH_REQUIRE_ACTIVATION=false \
       BORA_SIMULATOR_KEY="$(cat /proc/sys/kernel/random/uuid)" \
       BORA_CONFIRMATION_SECRET="$(cat /proc/sys/kernel/random/uuid)" \
       java -XX:ActiveProcessorCount=1 -XX:+UseSerialGC -XX:TieredStopAtLevel=1 -Xmx160m \
       -XX:AOTCacheOutput=api.aot -Dspring.context.exit=onRefresh -jar api.jar \
    && pg_ctl -m fast -w stop

FROM runtime
WORKDIR /app/application
COPY --from=training /tmp/application/ ./
COPY --from=java-build /workspace/apps/simulator/target/bora-simulator.jar /app/simulator.jar
COPY --from=web-build /app/dist /srv/bora
COPY infra/caddy/content-security-policy /etc/caddy/content-security-policy
COPY docs/imagens/operacao.gif docs/imagens/operacao.png infra/portfolio/loading.* /srv/bora/partida/
COPY --from=proxy /tmp/caddy /usr/bin/caddy
COPY infra/portfolio/Caddyfile infra/portfolio/start.sh /app/
RUN caddy validate --config /app/Caddyfile --adapter caddyfile
EXPOSE 10000
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "bash", "/app/start.sh"]
CMD []
