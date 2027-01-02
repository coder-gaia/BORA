# BORA no Render Free

Esta variante mantém o mapa, os pedidos, o rastreio, o treino e a operação no mesmo endereço
HTTPS. Ela usa um serviço web com React, Caddy, uma API Java, PostgreSQL 18 com PostGIS e o
simulador. A configuração inicial tem **4 entregadores e 2 lojas ativos**. A gravação que aparece
durante a partida é do cenário original, com 120 entregadores e 40 lojas.

**Todos os dados são temporários.** Use destinos fictícios. Quando a instância é substituída,
pedidos, sessões e links de rastreio podem deixar de funcionar. O mapa de ruas vem do repositório
e o cenário é gerado de novo. Os dados anteriores do Azure ficam fora desta implantação.

## Publicar a demonstração

1. Use um workspace **Hobby sem forma de pagamento**. Abra
   [Publicar a branch bora-render](https://render.com/deploy?repo=https://github.com/coder-gaia/BORA/tree/bora-render).
   Confirme o repositório `coder-gaia/BORA`, a branch `bora-render` e o arquivo
   [render.yaml](../../render.yaml). Use um nome livre para o Blueprint.
2. Revise a prévia. Ela deve criar somente **um Web Service Docker no plano Free**, sem disco,
   banco contratado ou alteração de serviço existente. Se pedir cartão, mostrar cobrança ou
   oferecer upgrade, pare antes de confirmar.
3. Aplique a configuração. Abra o endereço `https://...onrender.com` gerado pelo Render.
   A aplicação abre sozinha após o preparo. O estado **Live** já pode aparecer durante essa fase.
   No primeiro build o Docker compila o projeto, calcula as rotas e treina o cache da JVM.
4. No site, escolha **Sou loja**, crie um pedido e abra o rastreio em uma aba privada.
   Na área **Operação**, aguarde o simulador criar pedidos antes de usar filtros de histórico.

Outra forma de criar o mesmo serviço é usar **New > Web Service** e selecionar o repositório e
a branch acima. Use Docker com a raiz do repositório como contexto, o arquivo
`./infra/portfolio/Dockerfile`, plano Free, verificação HTTP em `/partida/health` e deploy automático
desligado. Escolha apenas uma das formas de publicação. Consulte o
[guia de publicação por branch](https://render.com/docs/deploy-to-render).

Para publicar uma atualização, abra o serviço `bora` e selecione
[Manual Deploy > Deploy latest commit](https://render.com/docs/deploys#manual-deploys).
Confira se o novo deploy mostra o commit esperado da branch `bora-render`.

## Manter o endereço do portfólio

O endereço do Render já funciona sem domínio próprio. Para usar `bora.alexandregaia.me`, valide
primeiro o endereço do Render. Adicione o subdomínio em **Settings > Custom Domains** e siga as
[instruções de DNS](https://render.com/docs/configure-other-dns). Troque somente o registro
antigo de `bora` por um CNAME apontando para o host `...onrender.com` atribuído ao serviço,
sem `https://` ou caminho. Confira registros conflitantes e volte ao Render para verificar o
domínio e o HTTPS. O domínio antigo é usado também nos metadados de compartilhamento da web.

O [plano gratuito](https://render.com/docs/free) suspende a instância após 15 minutos sem tráfego
de entrada. A próxima visita a reativa e pode levar alguns minutos. As 750 horas por mês,
o tráfego de saída e os minutos de build têm limites compartilhados no workspace. Sem forma de
pagamento, o serviço ou os builds podem ser suspensos ao atingir as cotas. Desative monitores
antigos do BORA que façam chamadas periódicas se reaproveitar o domínio. A agenda do Azure não
controla o Render. O fluxo de publicação da `main` é separado desta branch.

## Diagnóstico

| Caminho                      | Resposta esperada                                                       |
| ---------------------------- | ----------------------------------------------------------------------- |
| `/partida/health`            | HTTP 200 durante a apresentação. Depois, consulta a saúde da API.       |
| `/partida/status`            | HTTP 202 durante o preparo e 200 após a inicialização dos entregadores. |
| `/actuator/health/readiness` | HTTP 200 com banco e motor de rotas em `UP` após a partida.             |
| `/api/v1/simulator/scenario` | HTTP 404 pelo proxy público.                                            |

O Render termina TLS. O Caddy é a única entrada externa e encaminha o IP da
[entrada pública do Render](https://render.com/articles/host-pocketbase-on-render).
PostgreSQL e API escutam em loopback. As chaves da simulação, do banco e de confirmação são
geradas a cada partida. O [cache de classes](https://docs.spring.io/spring-boot/reference/packaging/aot-cache.html)
é preparado em uma etapa separada, sem copiar o banco de treino para a imagem final.

Este perfil prioriza visitas individuais. A API usa até sete conexões no pool e espaça o
despacho, a expiração de ofertas, a reconciliação e a atualização por WebSocket. O PostgreSQL
usa `synchronous_commit=off` apenas nesta demonstração descartável. Uma falha pode perder
gravações recentes já confirmadas. Para dados duráveis ou testes de carga, use um ambiente
separado com persistência e capacidade adequadas.

Para conferir a imagem localmente, execute na raiz em dois terminais. O primeiro mantém o
contêiner aberto até Ctrl+C. A opção `--cap-drop=ALL` verifica se o Caddy consegue iniciar
sem permissões especiais. A porta local serve para testes e o uso público requer HTTPS.

```sh
docker build -f infra/portfolio/Dockerfile -t bora-portfolio:local .
docker run --rm --cap-drop=ALL --cpus=0.1 --memory=488m --memory-swap=488m -p 127.0.0.1:19125:10000 bora-portfolio:local
```

No segundo, aguarde a mensagem de demonstração pronta antes dos testes.

```sh
node scripts/check-security.mjs http://127.0.0.1:19125
node scripts/check-http-continuity.mjs --url http://127.0.0.1:19125 --duration 20 --interval 2000 --timeout 12000 --demo-session
```

## Ensaio local de 02/01/2027

Em Docker Linux amd64, com 0,1 CPU, 488 MiB e sem swap adicional, a imagem pronta levou
115 segundos para iniciar a simulação. No Chrome, com TLS local, foram verificados o mapa via
WebSocket, a criação de pedido pela loja, o rastreio anônimo, o painel de operação e o aceite
de uma oferta de treino. As 17 verificações HTTP de segurança em loopback passaram.

Em duas janelas de 20 segundos, a sonda de sessão registrou 26/26 respostas válidas durante a
navegação (p95 de 6,73 s) e 30/30 depois (p95 de 0,73 s). O simulador registrou três falhas
de transporte, um conflito de posição e uma resposta 503 por atraso na gravação de GPS. Na
amostra de 153 segundos, os quatro entregadores estavam online e sem erros persistentes de
contrato. São medições locais de curta duração. O tempo real de abertura no Render depende
também da retomada do serviço e dos recursos disponíveis.

Em um novo ensaio com os mesmos limites e `--cap-drop=ALL`, a imagem anterior falhou ao
executar o Caddy. Após remover a permissão de portas privilegiadas do binário, a simulação
ficou pronta em 95 segundos. As 17 verificações de segurança e as 30 requisições da sonda
de sessão passaram.
