# Part 1 — Delphi Task Service + SQL Server (F01 + F04)

Serviço REST em Delphi/Object Pascal com persistência em SQL Server para as
features **F01 — Versioned task service and durable data** e **F04 — View task
statistics** do [`docs/PROJECT_PRD.md`](../docs/PROJECT_PRD.md).

Implementa:

- API versionada em `/api/v1` para listar, criar, consultar, alterar status e
  remover tarefas (`AC-F01-001`).
- Persistência real em SQL Server com sobrevivência a reinício do serviço
  (`AC-F01-002`).
- Regras de transição de status e `completedAt` UTC atômicas no banco.
- Validação estrita de entrada, erros padronizados e nenhuma mutação falha
  reportada como sucesso (`AC-F01-004`).
- Configuração por variáveis de ambiente e comunicação segura documentada sem
  segredos no repositório (`AC-F01-003`).
- Estatísticas reais no SQL Server em `GET /api/v1/statistics` (`AC-F04-001`,
  `AC-F04-002`): total de tarefas, média de prioridade das `PENDING` (`null`
  quando ausentes) e contagem de `COMPLETED` na janela UTC móvel inclusiva de
  sete dias.

## 1. Estrutura do projeto

```text
part-1-delphi-service-sql/
├── src/
│   ├── Domain/TaskManager.Domain.Task.pas
│   ├── Application/
│   │   ├── TaskManager.Application.Ports.pas
│   │   └── TaskManager.Application.TaskService.pas
│   ├── Infrastructure/
│   │   ├── TaskManager.Infrastructure.Config.pas
│   │   ├── TaskManager.Infrastructure.SQLServerTaskRepository.pas
│   │   └── TaskManager.Infrastructure.HttpServer.pas
│   ├── Api/
│   │   ├── TaskManager.Api.Types.pas
│   │   ├── TaskManager.Api.Json.pas
│   │   └── TaskManager.Api.Controller.pas
│   ├── TaskManager.Service.dpr
│   └── TaskManager.Service.dproj
├── tests/
│   ├── TaskManager.Tests.dpr / .dproj
│   ├── TaskManager.Tests.Domain.pas
│   ├── TaskManager.Tests.Config.pas
│   ├── TaskManager.Tests.Json.pas
│   ├── TaskManager.Tests.Service.pas
│   ├── TaskManager.Tests.Api.pas
│   ├── TaskManager.Tests.Support.pas
│   ├── TaskManager.IntegrationTests.dpr / .dproj
│   ├── TaskManager.Tests.Integration.pas
│   ├── e2e/verify-f01.ps1
│   └── e2e/verify-f04.ps1
├── sql/
│   ├── 000_create_database.sql
│   └── 001_create_tasks_schema.sql
├── docs/
│   ├── API_CONTRACT.md
│   ├── DATA_MODEL.md
│   └── SECURITY_AND_CONFIGURATION.md
└── build/                     (artefatos gerados, ignorados no git)
```

### Arquitetura

Arquitetura leve em camadas/hexagonal, sem dependências de terceiros além dos
componentes nativos do Delphi (Indy e FireDAC) e do driver ODBC do SQL Server:

- **Json** (`TaskManager.Api.Json`): serialização com `TStringBuilder` e parser
  estrito com limite de aninhamento 32 aplicado antes do `System.JSON`
  (varredura iterativa respeitando strings/escapes), rejeição de campos
  duplicados e erros padronizados.
- **Domain** (`TaskManager.Domain.Task`): entidade `TTask`, enum de status,
  `TTaskStatistics`, normalização/validação de título e prioridade e exceções de
  domínio. Não conhece HTTP nem banco.
- **Application** (`Ports`, `TaskService`): porta `ITaskRepository`, porta
  `ITaskService` e casos de uso da F01/F04 (incluindo `GetStatistics`). A
  dependência aponta para dentro (Infraestrutura depende de Application/Domain).
- **Infrastructure**:
  - `Config`: leitura/validação de variáveis de ambiente e resumo seguro sem
    segredos.
  - `SQLServerTaskRepository`: adaptador FireDAC/ODBC; conexão por operação
    (seguro para threads do Indy), SQL parametrizado, transição de status e
    timestamp atômicos, agregação de estatísticas em uma única consulta com
    `COUNT_BIG`, `AVG` decimal e `SYSUTCDATETIME()` capturado uma vez por
    requisição, erros de banco convertidos em `ETaskStorageException`.
  - `HttpServer`: host Indy `TIdTCPServer` com parser HTTP/1.1 incremental e
    limitado, adaptando requisições/respostas para o controller e respondendo
    JSON UTF-8. Não usa o buffer automático de `TIdHTTPServer`: aplica deadline
    de recebimento, limites de cabeçalhos (tokens estritos, sem espaço antes
    dos dois-pontos; valores brutos validados contra CTL antes de remover apenas
    OWS SP/HTAB), validação de trailers chunked, autenticação antes do
    corpo, rejeição antecipada de `Content-Length`/chunked acima de 65.536
    bytes, limite configurável de conexões simultâneas
    (`TASK_HTTP_MAX_CONNECTIONS`, excedente recebe `503 SERVICE_UNAVAILABLE`,
    seguido de drenagem limitada dos bytes do pedido antes do fechamento para
    evitar RST; backlog de escuta 128), timeout de envio via `SO_SNDTIMEO`
    (`TASK_HTTP_WRITE_TIMEOUT_SECONDS`) e uma requisição por conexão
    (`Connection: close`). O `WaitForData` recheca o `InputBuffer` após
    `Connected()` (evitando pausas intermitentes de ~500 ms) e o buffer não
    consumido é descartado antes do fechamento, garantindo uma única execução
    por contexto.
- **Api** (`Types`, `Json`, `Controller`): contrato HTTP/JSON independente do
  Indy, com roteamento (incluindo `GET /api/v1/statistics`), autenticação
  opcional por `X-API-Key`, validação estrita (incluindo rejeição de campos
  JSON duplicados), serialização invariante de números e `null`, e mapeamento
  de erros (`400/401/404/405/408/413/415/417/431/500/503`).
- **Composition root**: `src/TaskManager.Service.dpr`.

O PRD prefere Horse, mas não o exige. O ambiente Delphi instalado não possui
Horse pré-instalado; foram usados Indy nativo (`TIdTCPServer`) e
FireDAC/ODBC nativos, garantindo build reproduzível sem dependências externas.
Os padrões de projeto estão limitados ao necessário (ports/adapters, injeção de
dependência pelo composition root).

## 2. Pré-requisitos

- Delphi instalado: neste ambiente, compilador Embarcadero Delphi **31.0**
  (instalação RAD Studio/BDS 18.0), com Indy, FireDAC e DUnitX.
- **SQL Server** acessível (SQL Server 2022 neste ambiente) e
  `ODBC Driver 17 for SQL Server` (32 bits para Win32; 64 bits para Win64).
- `sqlcmd` para aplicar os scripts SQL e para os testes de integração/E2E.
- Windows PowerShell para o script E2E.

O cliente VCL (Parte 2 / F02–F04) fica em `part-2-vcl-client` e o grupo
compartilhado (F05) está na raiz (`TaskManager.groupproj`); o handoff
consolidado está no `README.md` da raiz.

## 3. Preparar o SQL Server

Configuração padrão local: servidor `localhost`, banco `delphi_challenge`,
autenticação integrada do Windows, `Encrypt=yes`,
`TrustServerCertificate=yes`. O banco dedicado `delphi_challenge` já foi
criado no ambiente de validação; ainda assim o script `000` é idempotente.

```powershell
# Opcional: cria o banco delphi_challenge se não existir
sqlcmd -S localhost -E -i sql\000_create_database.sql

# Aplica o schema idempotente de F01 no banco alvo
sqlcmd -S localhost -E -d delphi_challenge -i sql\001_create_tasks_schema.sql
```

Observação do ambiente: com autenticação integrada do Windows, `localhost` e
`localhost,1433` funcionam; `127.0.0.1` falhou no SSPI. Por isso o padrão de
`TASK_DB_SERVER` é `localhost`.

Scripts e modelo de dados: [`docs/DATA_MODEL.md`](docs/DATA_MODEL.md).

## 4. Configuração do serviço

Todas as configurações vêm de variáveis de ambiente. Nenhum segredo deve ser
gravado em arquivos versionados. A lista completa, padrões, riscos e checklist
de produção estão em
[`docs/SECURITY_AND_CONFIGURATION.md`](docs/SECURITY_AND_CONFIGURATION.md).

Resumo das principais variáveis:

| Variável | Padrão | Observação |
| --- | --- | --- |
| `TASK_LISTEN_HOST` | `127.0.0.1` | Loopback por padrão. |
| `TASK_LISTEN_PORT` | `8080` | Porta HTTP. |
| `TASK_HTTP_READ_TIMEOUT_SECONDS` | `10` | Prazo global de recebimento HTTP (`1`–`120`; exceder -> `408`). |
| `TASK_HTTP_WRITE_TIMEOUT_SECONDS` | `10` | Timeout de envio de resposta via `SO_SNDTIMEO` (`1`–`120`). |
| `TASK_HTTP_MAX_CONNECTIONS` | `64` | Máximo de conexões simultâneas (`1`–`1024`; excedente -> `503 SERVICE_UNAVAILABLE`). |
| `TASK_DB_SERVER` | `localhost` | Use `localhost` com autenticação integrada. |
| `TASK_DB_DATABASE` | `delphi_challenge` | Banco dedicado criado no ambiente. |
| `TASK_DB_USER` | *(vazio)* | Vazio = autenticação integrada do Windows. |
| `TASK_DB_PASSWORD` | *(vazio)* | **Segredo**; apenas via ambiente, quando usar login SQL. |
| `TASK_DB_ODBC_DRIVER` | `ODBC Driver 17 for SQL Server` | Driver ODBC instalado. |
| `TASK_DB_ENCRYPT` | `true` | Criptografia TLS na conexão ODBC. |
| `TASK_DB_TRUST_SERVER_CERTIFICATE` | `true` | Padrão local; em produção usar `false` com certificado confiável. |
| `TASK_DB_LOGIN_TIMEOUT_SECONDS` | `10` | Timeout de login (`1`–`120`). |
| `TASK_DB_COMMAND_TIMEOUT_SECONDS` | `15` | Timeout de comando SQL no FireDAC/ODBC (`1`–`300`; exceder -> `503`). |
| `TASK_API_KEY` | *(vazio)* | **Segredo** opcional; se definida, exige `X-API-Key` em todas as rotas `/api/v1`. |

Exemplo de execução local (PowerShell):

```powershell
$env:TASK_DB_SERVER = 'localhost'
$env:TASK_DB_DATABASE = 'delphi_challenge'
# Opcional para validação de autenticação:
# $env:TASK_API_KEY = '<valor-fornecido-pelo-ambiente>'
.\build\Win32\Debug\bin\TaskManager.Service.exe
```

O serviço inicia mesmo se o banco estiver temporariamente indisponível; nesse
caso as operações afetadas respondem `503 DATABASE_UNAVAILABLE`. Quando
executado em console interativo, pare com `Enter` ou `Ctrl+C`; quando iniciado
sem console interativo (launcher/processo), permanece ativo até ser encerrado.

## 5. Compilar

### Pela IDE Delphi

Abra `src\TaskManager.Service.dproj` (e, para testes,
`tests\TaskManager.Tests.dproj` e `tests\TaskManager.IntegrationTests.dproj`).
O grupo compartilhado com a Parte 2 está na raiz do repositório
(`..\TaskManager.groupproj`); consulte o `README.md` da raiz para o handoff
consolidado.

### Linha de comando (MSBuild / Delphi)

Resultados verificados neste ambiente (compilador 31.0, Win32 Debug e Release):

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\18.0'
$msbuild = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe'

& $msbuild src\TaskManager.Service.dproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild src\TaskManager.Service.dproj /t:Build /p:Config=Release /p:Platform=Win32
& $msbuild tests\TaskManager.Tests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild tests\TaskManager.IntegrationTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
```

Também foi verificado `dcc64` para o serviço Win64:

```powershell
& 'C:\Program Files (x86)\Embarcadero\Studio\18.0\bin\dcc64.exe' -Q -B `
  -Ebuild\Win64\Debug\bin -Nbuild\Win64\Debug\dcu `
  -Usrc\Domain;src\Application;src\Infrastructure;src\Api `
  src\TaskManager.Service.dpr
```

Artefatos gerados:

- Serviço Win32: `build\Win32\Debug\bin\TaskManager.Service.exe` e
  `build\Win32\Release\bin\TaskManager.Service.exe`
- Serviço Win64: `build\Win64\Debug\bin\TaskManager.Service.exe`
- Testes unitários/contrato: `build\Win32\Debug\tests\bin\TaskManager.Tests.exe`
- Testes de integração:
  `build\Win32\Debug\integration\bin\TaskManager.IntegrationTests.exe`

## 6. Contrato HTTP

Consulte [`docs/API_CONTRACT.md`](docs/API_CONTRACT.md). Resumo:

- `GET /api/v1/tasks`
- `POST /api/v1/tasks` — `{"title":"...","priority":0}`
- `GET /api/v1/tasks/{id}`
- `PATCH /api/v1/tasks/{id}/status` — `{"status":"PENDING"|"COMPLETED"}`
- `DELETE /api/v1/tasks/{id}`

Teste rápido com `curl`:

```powershell
curl.exe -i http://127.0.0.1:8080/api/v1/tasks
curl.exe -i -X POST http://127.0.0.1:8080/api/v1/tasks `
  -H "Content-Type: application/json" `
  -d '{"title":"Revisar contrato","priority":2}'
curl.exe -i -X PATCH http://127.0.0.1:8080/api/v1/tasks/1/status `
  -H "Content-Type: application/json" -d '{"status":"COMPLETED"}'
curl.exe -i -X DELETE http://127.0.0.1:8080/api/v1/tasks/1
```

Se `TASK_API_KEY` estiver definida, acrescente
`-H "X-API-Key: <valor>"` em todas as requisições. O cliente VCL deve usar essa
mesma base `/api/v1`, `Content-Type: application/json` em `POST`/`PATCH` e
tratar os códigos de erro documentados.

## 7. Testes e validação

### 7.1 Testes unitários/contrato (DUnitX — sem banco)

Cobrem regras de domínio, configuração/timeouts/limites de conexão, parsing
JSON estrito (incluindo limite de aninhamento 32 antes do `System.JSON`,
strings/escapes, malformed, campos duplicados), serialização JSON de
estatísticas (média `null`, separador decimal invariante), serviço de aplicação
com repositório fake e contrato HTTP completo do controller (rotas incluindo
`/api/v1/statistics`, normalização `%3F`, validação, status, erros, API key,
falhas de armazenamento, 500 sem vazamento).

```powershell
.\build\Win32\Debug\tests\bin\TaskManager.Tests.exe
```

Resultado verificado: **47 testes encontrados, 47 passaram, 0 falharam,
0 erros, 0 vazamentos**.

### 7.2 Testes de integração (DUnitX — SQL Server real)

Usam um banco dedicado de testes (padrão `delphi_challenge_test`), limpando
`dbo.Tasks` antes/depois de cada teste. Prepare o banco de testes:

```powershell
sqlcmd -S localhost -E -Q "IF DB_ID(N'delphi_challenge_test') IS NULL CREATE DATABASE [delphi_challenge_test];"
sqlcmd -S localhost -E -d delphi_challenge_test -i sql\001_create_tasks_schema.sql
```

```powershell
# Opcional: sobrescrever servidor/banco de testes
$env:TASK_TEST_DB_SERVER = 'localhost'
$env:TASK_TEST_DB_DATABASE = 'delphi_challenge_test'

.\build\Win32\Debug\integration\bin\TaskManager.IntegrationTests.exe
```

Resultado verificado: **9 testes encontrados, 9 passaram** — criação/lista/
busca, persistência após "reinício" (nova instância do repositório), regras de
timestamp de conclusão (`COMPLETED -> COMPLETED`, volta para `PENDING`,
novo `COMPLETED`), exclusão e operações em tarefa inexistente, constraints do
schema rejeitando dados inválidos, `TASK_DB_COMMAND_TIMEOUT_SECONDS`
interrompendo um `WAITFOR DELAY` de 2 s com timeout de 1 s e estatísticas reais:
tabela vazia (`null`/zero), fronteiras UTC inclusivas determinísticas com
`@NowUtc` explícito, transições/exclusões atualizando agregados e falha de banco
convertida em `ETaskStorageException`.

### 7.3 Verificação end-to-end HTTP (script PowerShell)

O script inicia o executável real, exercita o contrato HTTP em `/api/v1`,
reinicia o serviço, verifica persistência, indisponibilidade de banco e API
key. **Atenção:** o script executa `TRUNCATE TABLE dbo.Tasks` no banco alvo;
use um banco dedicado.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\e2e\verify-f01.ps1 `
  -Database delphi_challenge_test
```

Resultado verificado: **12/12 etapas concluídas com sucesso**, cobrindo
`AC-F01-001`, `AC-F01-002`, `AC-F01-003`, `AC-F01-004` e regressões de
transporte/parsing:

1. Banco preparado.
2. Serviço iniciado e lista inicial `[]`.
3. Criação de duas tarefas, trim de título, `Location`, listagem e busca.
4. Transições `PENDING -> COMPLETED -> COMPLETED -> PENDING -> COMPLETED`,
   verificação de timestamps e comparação com `CompletedAt` no SQL Server.
5. Validação, JSON inválido, mídia não suportada, corpo excedido, status
   inválido, id inválido, tarefa inexistente, método não permitido e
   estatísticas atuais (`200`, total/pendentes/janela coerentes); lista
   inalterada após falhas.
6. Reinício do serviço e confirmação dos dados persistidos.
7. Remoção (`204`), `404` subsequente e contagem direta no SQL Server.
8. Banco indisponível retornando `503 DATABASE_UNAVAILABLE` em leitura,
   escrita e estatísticas.
9. `TASK_API_KEY` exigindo `X-API-Key` (`401` sem/incorreta, `200/201` com a
   chave, inclusive nas estatísticas) sem expor a chave em respostas;
   requisição bruta sem chave com `Content-Length: 50000000` recebe `401` antes
   da leitura do corpo e, com chave, recebe `413`.
10. Regressões de transporte via socket bruto: `Content-Length` gigante ->
    `413` imediato; chunked com chunk gigante -> `413` sem alocar/ler o chunk;
    chunked cumulativo acima de 65.536 bytes -> `413` antes do chunk excedente;
    `Content-Length` duplicado -> `400 BAD_REQUEST`; chunked válido com/sem
    trailer válido -> `201`; D1 trailer sem dois-pontos e trailer de framing
    proibido -> `400 BAD_REQUEST` sem persistir tarefa; D2 espaço antes dos
    dois-pontos (`Content-Length : N`) -> `400 BAD_REQUEST` sem persistir; VT/FF/CR
    em `Content-Length`, `Transfer-Encoding` e trailers (bordas e interior) ->
    `400 BAD_REQUEST` sem persistir, enquanto OWS SP/HTAB válido segue `201`; `%3F`
    não vira separador de query (`404`), query literal `?ignored=1` segue `200`;
    slowloris (cabeçalhos parciais) e corpo parcial expiram com `408
    REQUEST_TIMEOUT` usando `TASK_HTTP_READ_TIMEOUT_SECONDS=1`; 20 GETs
    sequenciais não exibem pausas de ~500 ms; rejeições malformadas não geram
    WARN/ERROR falsos de timeout de envio/resposta; serviço segue saudável após
    as tentativas abusivas.
11. Guarda de profundidade JSON: `POST` e `PATCH` com 65.536 bytes / 32.768
    arrays aninhados -> `400 VALIDATION_ERROR` (`body`) sem derrubar o serviço;
    array aninhado em propriedade e malformed profundo -> rejeitados antes do
    parser; JSON malformed raso -> `400 INVALID_JSON`; título com 200 `[`,
    aspas/barras escapadas -> `201` preservado; tarefa existente permanece
    inalterada e legível.
12. Saturação/limites: com `TASK_HTTP_MAX_CONNECTIONS=2` e duas conexões
    ociosas, 12 conexões excedentes repetidas e mais 2 com envio do GET adiado
    em 5/10 ms recebem `503 SERVICE_UNAVAILABLE` completo (sem reset/EOF);
    após liberar as conexões, o serviço volta a responder `200`. Com
    `TASK_HTTP_WRITE_TIMEOUT_SECONDS=1`, o timeout de envio é aplicado ao socket
    sem divergência no diagnóstico, e uma lista de 4.000 tarefas responde `200`
    em menos de 5 s.

### 7.4 Verificação end-to-end das estatísticas (F04)

O script dedicado exercita o endpoint real contra SQL Server no banco de testes
(portas padrão isoladas `18281`/`18282`), incluindo dados persistidos por SQL
direto para a janela UTC e limpeza de `dbo.Tasks` ao final:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\e2e\verify-f04.ps1 `
  -Database delphi_challenge_test
```

Resultado verificado: **7/7 etapas concluídas com sucesso**, cobrindo
`AC-F04-001`, `AC-F04-002`, `IAC-J02-002` e `IAC-J03-001`:
1. Banco de testes preparado.
2. Banco vazio: `totalTasks=0`, `averagePendingPriority=null`,
   `recentlyCompletedLast7Days=0` (JSON exato).
3. Ciclo de vida: criar duas pendentes, completar (média exclui concluída e
   contagem entra), repetir `COMPLETED` (timestamp preservado e contagem única),
   voltar para `PENDING` (sai da contagem, volta à média), completar novamente,
   excluir pendente (média vira `null`) e excluir concluída (zera total/janela).
4. Janela UTC real com linhas persistidas via SQL (`-167h` dentro, `-8d` e
   futuro fora, `-7d` no instante do insert já fora do instante da requisição):
   total 6, média 2, recentes 1; consistência com `GET /api/v1/tasks`.
5. Rota/método (`405` com `Allow: GET`, `404` em subrota, query ignorada) e
   persistência das estatísticas após reinício do serviço.
6. `TASK_API_KEY`: `401` sem/chave incorreta e `200` com chave válida.
7. Banco indisponível: `503 DATABASE_UNAVAILABLE`.

## 8. Rastreabilidade dos critérios de aceite

| Critério | Implementação/evidência |
| --- | --- |
| **AC-F01-001** - criar, listar, alterar status e remover via versão inicial da API, afetando a tarefa persistida correta. | Rotas em `Controller` + SQL parametrizado no repositório; testes de contrato (47), integração SQL (9) e E2E passos 3-7. |
| **AC-F01-002** - após reinício do serviço, a lista retorna as tarefas persistidas e seus estados atuais. | Persistência em `dbo.Tasks`; teste de integração com nova instância do repositório; E2E passo 6 reinicia o processo do serviço e compara status/`completedAt`. |
| **AC-F01-003** - capacidades sob `/api/v1`; segurança de comunicação e configuração documentadas sem valores secretos. | Prefixo fixo `/api/v1`, contrato em `docs/API_CONTRACT.md`, configuração/segurança em `docs/SECURITY_AND_CONFIGURATION.md`, `X-API-Key` opcional + TLS via proxy documentado; nenhum segredo em arquivos/logs/respostas; E2E passos 9-12 (inclui autenticação antes do corpo, limites de transporte, profundidade JSON, normalização `%3F`, limite de conexões e timeout de envio). |
| **AC-F01-004** - requisição inválida, tarefa inexistente ou banco indisponível reportam falha e não reportam mutação falha como sucesso. | Validação estrita (inclusive campos JSON duplicados, aninhamento >32 e framing/trailer inválidos), erros padronizados `400/401/404/405/408/413/415/417/431/500/503` (`DATABASE_UNAVAILABLE`/`SERVICE_UNAVAILABLE`); timeouts de leitura/envio HTTP e de comando SQL; testes de contrato/integração e E2E passos 5, 8, 10-12; falha de storage testada em POST/PATCH/DELETE/GET/estatísticas. |
| **AC-F04-001** - tarefas persistidas com status/prioridades/tempos conhecidos retornam total atual, média das pendentes e contagem de concluídas na janela móvel de 7 dias. | Consulta agregada real em `SQLServerTaskRepository` (`COUNT_BIG`, `AVG` decimal, `DATEADD(day,-7,@NowUtc)` inclusivo), `GetStatistics` em Application/Controller/Json; testes unitários (47), integração SQL (9) com fronteiras determinísticas e E2E F04 7/7. |
| **AC-F04-002** - sem pendentes, média explicitamente indisponível; sem concluídas na janela, contagem zero. | SQL `AVG(CASE ... END)` retorna `NULL` para zero pendentes e o campo `HasAveragePendingPriority` serializa `null` (nunca `0`); `COUNT_BIG` retorna `0`; testes de serviço, API, JSON, integração e E2E (vazio, exclusão da última pendente e janela). |

## 9. Limitações e escopo

- **F02–F04 (cliente VCL)** ficam em `part-2-vcl-client`; **F05** (grupo e
  handoff) está em `TaskManager.groupproj` e `README.md` na raiz. O endpoint de
  estatísticas da F04 está implementado no serviço e documentado em
  [`docs/API_CONTRACT.md`](docs/API_CONTRACT.md) e
  [`docs/DATA_MODEL.md`](docs/DATA_MODEL.md).
- **TLS no processo:** o serviço HTTP não termina TLS internamente; para acesso
  remoto use proxy reverso TLS confiável e `TASK_API_KEY`. Em loopback local o
  padrão é HTTP.
- **Padrões locais de banco:** `TASK_DB_TRUST_SERVER_CERTIFICATE=true` e
  `TASK_API_KEY` vazia são convenientes para avaliação local; produção deve
  seguir o checklist de segurança documentado.
- **Sem paginação/ordenação configurável:** fora do escopo do PRD; a lista é
  ordenada por `id` crescente e retorna todas as tarefas.
- **Win64:** o executável do serviço compila com `dcc64`; os testes DUnitX
  Win32 foram executados com as bibliotecas DUnitX fornecidas para Win32.
- **Timeout de envio:** é aplicado via `SO_SNDTIMEO` do sistema operacional; o
  E2E valida a leitura de volta da opção no socket, o diagnóstico sem
  divergência e uma resposta grande (4.000 tarefas). Um peer real com janela
  TCP zero não é simulado porque os buffers de loopback do Windows absorvem
  respostas grandes; ao saturar um cliente real, o envio é abortado pelo
  timeout do socket.
- **Fechamento das conexões excedentes:** o `503` é escrito antes da drenagem e
  o servidor drena os bytes do pedido com orçamento limitado (espera até 50 ms
  pelo primeiro byte, 100 ms no total e 16 KB) para fechar sem RST e preservar
  a resposta. Clientes que atrasem o envio além desse orçamento ou enviem
  corpos maiores que 16 KB podem ainda observar reset; clientes ociosos gastam
  no máximo esse orçamento no thread ouvinte. O limite de conexões simultâneas
  (`TASK_HTTP_MAX_CONNECTIONS`) permanece inalterado e o backlog de escuta é
  128.
