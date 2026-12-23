# Delphi Task Manager — Handoff de desenvolvimento e avaliação (F05)

Repositório com as duas partes do desafio Delphi descritas em
[`docs/PROJECT_PRD.md`](docs/PROJECT_PRD.md):

- **Parte 1 — serviço REST Delphi + SQL Server** em
  [`part-1-delphi-service-sql`](part-1-delphi-service-sql): API versionada em
  `/api/v1` para listar, criar, consultar, alterar status e remover tarefas,
  além das estatísticas agregadas (`F01`/`F04`), com persistência em SQL Server
  e configuração segura sem segredos no repositório.
- **Parte 2 — cliente Delphi VCL** em
  [`part-2-vcl-client`](part-2-vcl-client): interface desktop para listar e
  criar tarefas, alterar status/remover tarefas e visualizar estatísticas
  (`F02`/`F03`/`F04`), consumindo exclusivamente a API `/api/v1` do serviço.

O grupo de projetos [`TaskManager.groupproj`](TaskManager.groupproj) na raiz
permite abrir os dois projetos juntos no Delphi IDE (`F05`, `AC-F05-001`). Este
README é o ponto de entrada de handoff: reúne pré-requisitos, estrutura de
dados, configuração segura, setup do SQL Server/serviço/cliente, passos de
execução, testes e checklist de avaliação (`AC-F05-002`, `IAC-J04-001`).

> **Sem segredos no repositório:** nenhum arquivo versionado contém senha de
> banco, chave de API ou arquivo `.env`. Todos os valores sensíveis vêm do
> ambiente; onde aparecem abaixo são apenas nomes de variáveis ou placeholders
> como `<valor-fornecido-pelo-ambiente>`.

## 1. Estrutura do repositório

```text
.
├── TaskManager.groupproj              # Grupo Delphi (raiz) com os dois projetos
├── README.md                          # Este handoff (F05)
├── .gitignore                         # Artefatos de IDE/build/logs (não esconde fontes)
├── docs/
│   ├── PROJECT_PRD.md                 # Requisitos e critérios de aceite
│   └── teste_delphi.pdf               # Brief original
├── part-1-delphi-service-sql/
│   ├── src/                           # TaskManager.Service.dpr/.dproj e unidades
│   ├── vendor/horse/                  # Horse 3.3.17 vendorizado (MIT) + VERSION/LICENSE
│   ├── tests/                         # DUnitX, integração SQL e e2e/verify-f01.ps1, verify-f04.ps1
│   ├── sql/
│   │   ├── 000_create_database.sql
│   │   └── 001_create_tasks_schema.sql
│   ├── docs/
│   │   ├── API_CONTRACT.md
│   │   ├── DATA_MODEL.md
│   │   └── SECURITY_AND_CONFIGURATION.md
│   └── README.md
└── part-2-vcl-client/
    ├── src/                           # TaskManager.Client.dpr/.dproj, forms e unidades
    ├── vendor/restrequest4delphi/     # RESTRequest4Delphi v4.0.34 vendorizado (MIT) + VERSION/LICENSE
    ├── tests/                         # DUnitX, UI smoke, integração e e2e/verify-f02.ps1
    ├── docs/CONFIGURATION_AND_SECURITY.md
    └── README.md
```

Saídas de compilação ficam em `build/` dentro de cada parte (ignoradas pelo
`.gitignore`), separadas entre serviço e cliente.

## 2. Pré-requisitos

| Requisito                     | Observação                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Windows                       | Ambiente de desenvolvimento/execução das duas partes.                                                                                                                                                                                                                                                                                                                                                                                                                       |
| Delphi / RAD Studio           | Neste ambiente: compilador **Embarcadero Delphi 31.0** (instalação RAD Studio/BDS 18.0), com VCL, Indy, FireDAC e DUnitX. O `.groupproj` segue o formato de grupo do BDS 18.0 (`Default.Personality.12`). O backend usa **Horse 3.3.17** vendorizado em `part-1-delphi-service-sql\vendor\horse` e o cliente usa **RESTRequest4Delphi v4.0.34** vendorizado em `part-2-vcl-client\vendor\restrequest4delphi` (motor `RR4D_NETHTTP`; sem instalação Boss/internet no build). |
| MSBuild / `dcc32`             | Para build por linha de comando; o MSBuild usado neste ambiente está em `C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe` e o Delphi em `C:\Program Files (x86)\Embarcadero\Studio\18.0`.                                                                                                                                                                                                                                      |
| SQL Server                    | Instância acessível (SQL Server 2022 neste ambiente). Autenticação integrada do Windows é o padrão; login SQL é opcional.                                                                                                                                                                                                                                                                                                                                                   |
| ODBC Driver 17 for SQL Server | `ODBC Driver 17 for SQL Server` — 32 bits para executáveis Win32 e 64 bits para Win64.                                                                                                                                                                                                                                                                                                                                                                                      |
| `sqlcmd`                      | Aplicar scripts SQL e executar verificações de integração/E2E.                                                                                                                                                                                                                                                                                                                                                                                                              |
| PowerShell                    | Scripts E2E (`verify-f01.ps1`, `verify-f04.ps1`, `verify-f02.ps1`) e comandos de build/execução.                                                                                                                                                                                                                                                                                                                                                                            |

O cliente VCL usa o **RESTRequest4Delphi v4.0.34** vendorizado (MIT, com
`VERSION.md`, `LICENSE` e patches locais de compatibilidade/segurança em
`part-2-vcl-client\vendor\restrequest4delphi`) com o motor `RR4D_NETHTTP`, que
usa `TNetHTTPClient`/`THTTPClient` do Delphi (WinHTTP/Schannel do Windows).
Não há dependência de DLLs OpenSSL no processo Delphi nem necessidade de
Boss/internet no build.

## 3. Abrir o grupo e compilar

### Pela IDE Delphi

1. Abra `TaskManager.groupproj` na raiz (Arquivo > Abrir Projeto ou duplo
   clique).
2. No **Project Manager** devem aparecer os dois projetos com caminhos
   relativos ao grupo:
   - `part-1-delphi-service-sql\src\TaskManager.Service.dproj` (serviço console);
   - `part-2-vcl-client\src\TaskManager.Client.dproj` (aplicação VCL).
3. Selecione a configuração **Debug** ou **Release** e plataforma **Win32** e
   use **Project > Build All Projects** (ou compile cada projeto). As saídas
   ficam em `part-1-delphi-service-sql\build\Win32\<Config>\bin` e
   `part-2-vcl-client\build\Win32\<Config>\bin`.
4. Os projetos de teste (`tests\*.dproj`) não fazem parte do grupo de aplicação;
   abra-os separadamente na IDE ou compile-os por MSBuild conforme a seção 7.

### Por linha de comando (MSBuild)

Execute a partir da raiz do repositório (PowerShell):

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\18.0'
$msbuild = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe'

# Pelos projetos individuais
& $msbuild part-1-delphi-service-sql\src\TaskManager.Service.dproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild part-2-vcl-client\src\TaskManager.Client.dproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild part-1-delphi-service-sql\src\TaskManager.Service.dproj /t:Build /p:Config=Release /p:Platform=Win32
& $msbuild part-2-vcl-client\src\TaskManager.Client.dproj /t:Build /p:Config=Release /p:Platform=Win32

# Pelo grupo (compila os dois projetos)
& $msbuild TaskManager.groupproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild TaskManager.groupproj /t:Build /p:Config=Release /p:Platform=Win32
```

O grupo referencia os `.dproj` por caminhos relativos e usa os targets nativos
`CodeGear.Group.Targets` do Delphi; não há dependência de compilação entre
serviço e cliente. A dependência entre eles é apenas de execução (o serviço
precisa estar no ar para o cliente acessar a API).

### 3.1 Padrões de projeto e arquitetura (Factory Method / Abstract Factory)

As duas partes seguem ports/adapters com injeção de dependência (DI) no
composition root e, no cliente, separação MVP (presenters/views/adapters). O
diferencial de Factorys do brief é atendido por fábricas reais, usadas na
composição de produção e cobertas por testes:

- **Parte 1 — serviço (backend):** `ITaskApplicationFactory`
  (`TaskManager.Application.Ports`) define a família de produtos
  `CreateRepository`/`CreateService`. Em
  `part-1-delphi-service-sql/src/Infrastructure/TaskManager.Infrastructure.TaskApplicationFactory.pas`,
  `TTaskApplicationFactory` implementa a base com os Factory Methods virtuais
  `CreateRepositoryInstance` e `CreateServiceInstance`, e
  `TSQLServerTaskApplicationFactory` é a família de produção (repositório SQL
  Server + `TTaskService`). O composition root `TaskManager.Service.dpr` obtém
  repositório e serviço por `LFactory: ITaskApplicationFactory`, sem instanciar
  diretamente os adaptadores/serviço. Detalhes em
  [`part-1-delphi-service-sql/README.md`](part-1-delphi-service-sql/README.md).
- **Parte 2 — cliente VCL:** `ITaskApiFactory`/`TTaskApiFactory` em
  `part-2-vcl-client/src/Infrastructure/TaskManager.Client.ApiFactory.pas`
  formam a Abstract Factory da família transporte + API REST, com os Factory
  Methods protegidos `NewTransport`/`NewTaskApi` e os métodos
  `CreateTaskApi`/`CreateTaskApiFromSettings`/`New` (além de
  `CreateTransport`). O composition root `TaskManager.Client.dpr` obtém
  `ITaskApi` por `TTaskApiFactory.New.CreateTaskApiFromSettings(LSettings)`;
  presenters e views permanecem desacoplados de VCL/HTTP/JSON pelo MVP +
  ports/adapters. Detalhes em
  [`part-2-vcl-client/README.md`](part-2-vcl-client/README.md).

Contagens atuais de testes unitários/contrato: **53 no backend** e **115 no
cliente** (detalhes e comandos nos READMEs das partes).

## 4. Estrutura de dados e API

Modelo completo, constraints, consultas SQL de referência e transições:
[`part-1-delphi-service-sql/docs/DATA_MODEL.md`](part-1-delphi-service-sql/docs/DATA_MODEL.md).
Contrato HTTP/JSON completo (rotas, validação, erros):
[`part-1-delphi-service-sql/docs/API_CONTRACT.md`](part-1-delphi-service-sql/docs/API_CONTRACT.md).

### Tabela `dbo.Tasks`

| Coluna        | Tipo SQL              | Regra                                                                                                                                 |
| ------------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `Id`          | `INT IDENTITY(1,1)`   | Chave primária; identidade estável gerada pelo SQL Server (`> 0`).                                                                    |
| `Title`       | `NVARCHAR(200)`       | Obrigatório; o serviço remove espaços externos; após `trim`, 1–200 caracteres e sem caracteres de controle (`U+0000`–`U+001F`).       |
| `Priority`    | `INT`                 | Inteiro de 32 bits não negativo: `0` a `2147483647`; frações/expoentes/strings não são aceitos na API.                                |
| `Status`      | `VARCHAR(16)`         | Somente `PENDING` ou `COMPLETED` (maiúsculas). Toda tarefa nova nasce `PENDING`.                                                      |
| `CompletedAt` | `DATETIME2(7)` `NULL` | UTC da transição mais recente para `COMPLETED` (`SYSUTCDATETIME()`); `NULL` quando `PENDING`; gerenciado exclusivamente pelo serviço. |

Constraints: `PK_Tasks`, `CK_Tasks_Title_NotBlank` (`LEN(LTRIM(RTRIM(Title))) > 0`),
`CK_Tasks_Priority_Range` (`Priority >= 0`), `CK_Tasks_Status` (`PENDING`/`COMPLETED`)
e `CK_Tasks_CompletedAt_Consistency` (consistência entre status e timestamp). Há
índice não clusterizado `IX_Tasks_Status_CompletedAt` para as estatísticas.
`DELETE` é físico: tarefas removidas não participam de listagem nem de
estatísticas.

### Regras de status e estatísticas

- `PENDING -> COMPLETED`: define `CompletedAt` (UTC). `COMPLETED -> PENDING`:
  limpa `CompletedAt`. `COMPLETED -> COMPLETED`: mantém o timestamp
  (idempotente). Completar novamente após reabrir gera novo `CompletedAt`.
- `GET /api/v1/statistics` retorna:
  - `totalTasks`: quantidade atual de tarefas (qualquer status);
  - `averagePendingPriority`: média aritmética das prioridades das tarefas
    atualmente `PENDING`, ou `null` quando não há pendentes (nunca `0`); o
    cliente exibe **"Indisponível (não há tarefas pendentes)"**;
  - `recentlyCompletedLast7Days`: quantidade de tarefas atualmente `COMPLETED`
    cujo `CompletedAt` está na janela móvel de 7 dias encerrada no instante da
    requisição, inclusive nos dois limites; zero quando nenhuma se qualifica.

### API `/api/v1` (resumo)

URL local padrão: `http://127.0.0.1:8080/api/v1`. Respostas e erros em JSON
UTF-8; `POST`/`PATCH` exigem `Content-Type: application/json`; `X-API-Key` é
opcional conforme configuração do serviço; `GET /api/v1/statistics` pertence à
F04.

| Método   | Rota                        | Sucesso | Descrição                                                                                |
| -------- | --------------------------- | ------- | ---------------------------------------------------------------------------------------- |
| `GET`    | `/api/v1/tasks`             | `200`   | Lista todas as tarefas ordenadas por `id`.                                               |
| `POST`   | `/api/v1/tasks`             | `201`   | Cria tarefa (`title`, `priority`); retorna a tarefa `PENDING`.                           |
| `GET`    | `/api/v1/tasks/{id}`        | `200`   | Consulta uma tarefa; `404` se não existir.                                               |
| `PATCH`  | `/api/v1/tasks/{id}/status` | `200`   | Altera status (`PENDING`/`COMPLETED`).                                                   |
| `DELETE` | `/api/v1/tasks/{id}`        | `204`   | Remove fisicamente a tarefa; `404` se não existir.                                       |
| `GET`    | `/api/v1/statistics`        | `200`   | `totalTasks`, `averagePendingPriority` (número ou `null`), `recentlyCompletedLast7Days`. |

Códigos de erro JSON documentados da API incluem `400 INVALID_JSON`/`VALIDATION_ERROR`,
`401 UNAUTHORIZED`, `404 NOT_FOUND`, `405 METHOD_NOT_ALLOWED`,
`413 PAYLOAD_TOO_LARGE`, `415 UNSUPPORTED_MEDIA_TYPE`,
`500 INTERNAL_ERROR` e `503 DATABASE_UNAVAILABLE`. O transporte Horse/Indy pode
gerar erros próprios sem envelope JSON (por exemplo `400`/`411` ou fechamento
de conexão); o comportamento real e as limitações do provider estão em
[`API_CONTRACT.md`](part-1-delphi-service-sql/docs/API_CONTRACT.md).

## 5. Configuração segura (sem segredos)

Toda configuração vem de variáveis de ambiente. Nenhum segredo deve ser
colocado em scripts, documentação ou arquivos versionados; logs e respostas não
expõem senha nem chave.

### Serviço (Parte 1)

Referência completa: [`part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md`](part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md).

| Variável                           | Padrão                          | Sensível? | Descrição                                                                                                                             |
| ---------------------------------- | ------------------------------- | --------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `TASK_LISTEN_HOST`                 | `127.0.0.1`                     | Não       | Endereço de escuta; loopback por padrão.                                                                                              |
| `TASK_LISTEN_PORT`                 | `8080`                          | Não       | Porta HTTP (`1`–`65535`).                                                                                                             |
| `TASK_HTTP_READ_TIMEOUT_SECONDS`   | `10`                            | Não       | Timeout de leitura de socket do Horse/Indy (`1`–`120` s; pode encerrar a conexão sem JSON `408`).                                     |
| `TASK_HTTP_WRITE_TIMEOUT_SECONDS`  | `10`                            | Não       | Validado na configuração (`1`–`120` s); não aplicado pelo provider Horse 3.3.17 Console/Indy.                                         |
| `TASK_HTTP_MAX_CONNECTIONS`        | `64`                            | Não       | Limite de conexões do Horse/Indy (`1`–`1024`; excedente encerrado no provider sem JSON `503`).                                        |
| `TASK_DB_SERVER`                   | `localhost`                     | Não       | Servidor/instância SQL Server; com autenticação integrada use `localhost` (não `127.0.0.1`, que falha no SSPI neste ambiente).        |
| `TASK_DB_DATABASE`                 | `delphi_challenge`              | Não       | Nome do banco de dados.                                                                                                               |
| `TASK_DB_USER`                     | vazio                           | Não       | Usuário SQL; vazio = autenticação integrada do Windows.                                                                               |
| `TASK_DB_PASSWORD`                 | vazio                           | **Sim**   | Senha do login SQL, somente via ambiente quando `TASK_DB_USER` for definido.                                                          |
| `TASK_DB_ODBC_DRIVER`              | `ODBC Driver 17 for SQL Server` | Não       | Driver ODBC (bits conforme executável).                                                                                               |
| `TASK_DB_ENCRYPT`                  | `true`                          | Não       | Criptografia TLS na conexão ODBC com o SQL Server.                                                                                    |
| `TASK_DB_TRUST_SERVER_CERTIFICATE` | `true`                          | Não       | Aceita certificado autoassinado; em produção use `false` com certificado confiável.                                                   |
| `TASK_DB_LOGIN_TIMEOUT_SECONDS`    | `10`                            | Não       | Timeout de login/conexão (`1`–`120`).                                                                                                 |
| `TASK_DB_COMMAND_TIMEOUT_SECONDS`  | `15`                            | Não       | Timeout de comandos SQL (`1`–`300`).                                                                                                  |
| `TASK_API_KEY`                     | vazio                           | **Sim**   | Chave compartilhada opcional; quando definida, exige `X-API-Key` em todas as requisições. Vazio desabilita autenticação (modo local). |

### Cliente VCL (Parte 2)

Referência completa: [`part-2-vcl-client/docs/CONFIGURATION_AND_SECURITY.md`](part-2-vcl-client/docs/CONFIGURATION_AND_SECURITY.md).

| Variável                          | Padrão                         | Sensível? | Descrição                                                                                                                                                                                                   |
| --------------------------------- | ------------------------------ | --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TASK_CLIENT_BASE_URL`            | `http://127.0.0.1:8080/api/v1` | Não       | URL base completa da API; deve terminar em `/api/v1`, sem usuário/senha, query ou fragmento. `http://` é aceito somente para loopback (`localhost`, `127.0.0.0/8`, `::1`); hosts remotos exigem `https://`. |
| `TASK_CLIENT_API_KEY`             | vazio                          | **Sim**   | Chave enviada em `X-API-Key`; quando o serviço usa `TASK_API_KEY`, o cliente deve ser configurado com o mesmo valor. Nunca é exibida/logada.                                                                |
| `TASK_CLIENT_CONNECT_TIMEOUT_MS`  | `5000`                         | Não       | Timeout de conexão (`100`–`120000` ms).                                                                                                                                                                     |
| `TASK_CLIENT_RESPONSE_TIMEOUT_MS` | `10000`                        | Não       | Timeout de resposta (`100`–`120000` ms).                                                                                                                                                                    |

### Segurança de comunicação (resumo)

- **Local:** o serviço escuta em `127.0.0.1:8080` e o cliente usa
  `http://127.0.0.1:8080/api/v1` (loopback). A chave de API é opcional em modo
  local; recomenda-se habilitá-la em ambientes compartilhados.
- **Remoto/TLS:** o serviço não termina TLS internamente. Publique-o atrás de
  um proxy reverso TLS confiável (IIS/NGINX equivalente) com certificado válido
  e aponte `TASK_CLIENT_BASE_URL` para `https://.../api/v1`. O cliente valida o
  certificado pelo repositório do Windows (WinHTTP/Schannel via
  `RESTRequest4Delphi`/`RR4D_NETHTTP`), não desabilita validação, não usa
  cookies e não segue redirecionamentos.
- **Chave de API:** enviada somente em `X-API-Key`, nunca em URL/logs; sobre
  loopback HTTP é permitida para desenvolvimento local; em tráfego remoto use
  sempre HTTPS. Compare o valor configurado no cliente com o `TASK_API_KEY` do
  serviço.
- **Banco:** `TASK_DB_ENCRYPT=true` por padrão; em produção use
  `TASK_DB_TRUST_SERVER_CERTIFICATE=false` e certificado confiável. Prefira
  autenticação integrada ou login SQL de privilégio mínimo em `dbo.Tasks`.
- **Arquivos:** nunca versionar `.env`, senhas, chaves, logs ou `*.local`.
  O `.gitignore` da raiz e os das partes ignoram artefatos de build/IDE/logs e
  `.env*`, sem esconder fontes/documentação.

## 6. Preparar o SQL Server

Scripts idempotentes em `part-1-delphi-service-sql\sql`:

```powershell
# 1) (Opcional) cria o banco delphi_challenge se não existir
sqlcmd -S localhost -E -i part-1-delphi-service-sql\sql\000_create_database.sql

# 2) Aplica o schema idempotente (tabela dbo.Tasks, constraints e índice)
sqlcmd -S localhost -E -d delphi_challenge -i part-1-delphi-service-sql\sql\001_create_tasks_schema.sql
```

Para um banco de testes dedicado (usado pelos testes de integração/E2E):
os scripts E2E executam `TRUNCATE TABLE dbo.Tasks` no banco alvo e devem ser
apontados somente para um banco de teste dedicado, nunca para `delphi_challenge`.
As guardas são aplicadas antes de qualquer operação SQL: `verify-f01.ps1` e
`verify-f04.ps1` têm padrão `delphi_challenge_test` e recusam tanto
`delphi_challenge` quanto bancos cujo nome não contenha `test`; `verify-f02.ps1`
tem padrão `delphi_challenge_test` e recusa `delphi_challenge`. Ainda assim,
informe explicitamente `-Database delphi_challenge_test` (ou outro banco
dedicado de teste) e coordene a janela de execução.

```powershell
sqlcmd -S localhost -E -Q "IF DB_ID(N'delphi_challenge_test') IS NULL CREATE DATABASE [delphi_challenge_test];"
sqlcmd -S localhost -E -d delphi_challenge_test -i part-1-delphi-service-sql\sql\001_create_tasks_schema.sql
```

`sqlcmd -S localhost -E` usa autenticação integrada do Windows. Para login SQL,
siga o documento de configuração do serviço e forneça `TASK_DB_USER` /
`TASK_DB_PASSWORD` apenas pelo ambiente.

## 7. Executar serviço e cliente

### 7.1 Iniciar o serviço (Parte 1)

Compile o projeto (seção 3) e execute em um terminal PowerShell:

```powershell
$env:TASK_DB_SERVER = 'localhost'
$env:TASK_DB_DATABASE = 'delphi_challenge'
# Opcional: autenticação por chave compartilhada (não versionar o valor real)
# $env:TASK_API_KEY = '<valor-fornecido-pelo-ambiente>'
.\part-1-delphi-service-sql\build\Win32\Debug\bin\TaskManager.Service.exe
```

O serviço inicia em `http://127.0.0.1:8080/api/v1` (por padrão), informa um
resumo seguro sem segredos e permanece ativo; em console interativo pare com
`Enter` ou `Ctrl+C`. Ele pode iniciar mesmo com o banco temporariamente
indisponível; nesse caso as operações afetam falha com `503
DATABASE_UNAVAILABLE`. Teste rápido:

```powershell
curl.exe -i http://127.0.0.1:8080/api/v1/tasks
curl.exe -i http://127.0.0.1:8080/api/v1/statistics
```

### 7.2 Abrir/executar o cliente VCL (Parte 2)

Em outro terminal, com o serviço no ar, configure a conexão e execute:

```powershell
$env:TASK_CLIENT_BASE_URL = 'http://127.0.0.1:8080/api/v1'
# Se o serviço tiver TASK_API_KEY, use o mesmo valor:
# $env:TASK_CLIENT_API_KEY = '<mesmo-valor-configurado-no-servico>'
.\part-2-vcl-client\build\Win32\Debug\bin\TaskManager.Client.exe
```

Também é possível compilar pelo grupo no Delphi IDE e executar o
`TaskManager.Client.exe` gerado em `part-2-vcl-client\build\Win32\<Config>\bin`.

Operação da interface:

- **Lista (aplicação inicia nela):** mostra ID, título, prioridade e status
  (`Pendente`/`Concluída`); `Atualizar`/`F5` recarrega do serviço; estados
  carregando, vazio e serviço indisponível (com `Tentar novamente`).
- **Nova tarefa (`Ctrl+N`):** formulário com título e prioridade; validação
  local (título 1–200 sem caracteres de controle; prioridade inteira
  0–2147483647), preservação do que foi digitado em erro de validação/serviço,
  retry e retorno à lista atualizada somente após confirmação; `Enter` salva,
  `Esc` cancela; status inicial sempre `PENDING`.
- **F03 (tarefa selecionada):** `Concluir tarefa`, `Reabrir tarefa`, `Excluir
tarefa` (ou `Delete`) com confirmação modal; refresh após sucesso; falha
  mantém a lista com banner recuperável (`Tentar novamente` e `Atualizar
lista`), tarefa inexistente (`404`) orienta atualizar a lista.
- **F04 (`Ver estatísticas`):** abre a view modal que consulta o serviço no
  momento da abertura/retry e mostra total de tarefas, prioridade média
  (número ou **Indisponível (não há tarefas pendentes)** para `null`) e
  concluídas nos últimos 7 dias; `Voltar`/`Esc` retorna à lista.

O cliente não persiste tarefas/estatísticas localmente; toda leitura e mutação
passa pela API `/api/v1`.

## 8. Testes e verificação

Os projetos de teste ficam fora do grupo de aplicação e são compilados/executados
individualmente. Todos os comandos abaixo partem da raiz do repositório.

### 8.1 Parte 1 — serviço

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\18.0'
$msbuild = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe'

& $msbuild part-1-delphi-service-sql\tests\TaskManager.Tests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
.\part-1-delphi-service-sql\build\Win32\Debug\tests\bin\TaskManager.Tests.exe

& $msbuild part-1-delphi-service-sql\tests\TaskManager.IntegrationTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
# Requer SQL Server e banco de teste preparado (padrão delphi_challenge_test)
.\part-1-delphi-service-sql\build\Win32\Debug\integration\bin\TaskManager.IntegrationTests.exe

# E2E HTTP do serviço (guarda antes do SQL; padrão delphi_challenge_test; recusa delphi_challenge e nome sem 'test').
# Executa TRUNCATE TABLE dbo.Tasks no banco de teste alvo.
powershell -NoProfile -ExecutionPolicy Bypass -File part-1-delphi-service-sql\tests\e2e\verify-f01.ps1 -Database delphi_challenge_test

# E2E HTTP das estatísticas F04 (mesma guarda antes do SQL; padrão delphi_challenge_test; portas isoladas).
powershell -NoProfile -ExecutionPolicy Bypass -File part-1-delphi-service-sql\tests\e2e\verify-f04.ps1 -Database delphi_challenge_test
```

Detalhes, contagens (53 testes unitários/contrato nesta parte) e limitações da
Parte 1: [`part-1-delphi-service-sql/README.md`](part-1-delphi-service-sql/README.md).

### 8.2 Parte 2 — cliente VCL

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\18.0'
$msbuild = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe'

& $msbuild part-2-vcl-client\tests\TaskManager.Client.Tests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
.\part-2-vcl-client\build\Win32\Debug\tests\bin\TaskManager.Client.Tests.exe

& $msbuild part-2-vcl-client\tests\TaskManager.Client.UiSmoke.dproj /t:Build /p:Config=Debug /p:Platform=Win32
.\part-2-vcl-client\build\Win32\Debug\ui-smoke\bin\TaskManager.Client.UiSmoke.exe

& $msbuild part-2-vcl-client\tests\TaskManager.Client.IntegrationTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
```

E2E integrado cliente → serviço → SQL Server (o script sobe um processo próprio
do serviço em porta isolada e usa banco de teste dedicado; recusa
`delphi_challenge` e executa `TRUNCATE TABLE dbo.Tasks` no banco de teste):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File part-2-vcl-client\tests\e2e\verify-f02.ps1
```

O script cobre F02/F03 e executa os testes reais de estatísticas F04
automaticamente quando `GET /api/v1/statistics` responde `200` (caso o endpoint
retorne `404`, avisa e ignora apenas os testes reais F04). Detalhes, contagens
(115 testes unitários/contrato no cliente) e limitações do cliente:
[`part-2-vcl-client/README.md`](part-2-vcl-client/README.md).

### 8.3 Verificação da F05 (grupo e handoff)

Critérios de verificação e evidências obtidas neste ambiente (Delphi 31.0/BDS
18.0, Windows):

- **Estrutura:** `TaskManager.groupproj` é XML válido; os dois `<Projects
Include="...">` usam caminhos relativos à raiz, existem e apontam para os
  `.dproj` corretos (GUIDs conferidos).
- **Build:** pelo grupo, `TaskManager.groupproj /t:Build` em **Win32 Debug** e
  **Release** compilou os dois projetos com saída `0` (via
  `CodeGear.Group.Targets`), gerando `TaskManager.Service.exe` e
  `TaskManager.Client.exe` nos respectivos `build\`; os projetos também compilam
  individualmente.
- **IDE:** o grupo declara `Default.Personality.12` (formato de grupo do BDS
  18.0) e referencia os projetos com seus GUIDs e configurações reais para
  abertura no Delphi IDE (o Project Manager deve exibir os dois projetos). O
  `bds.exe` foi iniciado com `TaskManager.groupproj` e permaneceu responsivo
  com o projeto da Parte 1 como ativo
  (`TaskManager.Service - Delphi 10.1 Berlin - TaskManager.Service.dproj`); a
  confirmação visual dos dois nós no Project Manager não pôde ser automatizada
  porque o Computer Use estava desligado (o UIA não expôs a árvore do Project
  Manager). A conferência visual do grupo no IDE deve ser feita manualmente
  pelo avaliador seguindo a seção 3.
- **Documentação e segredos:** este README e os documentos das partes cobrem
  dados, setup, configuração e execução sem valores secretos; os links locais
  dos três READMEs foram verificados e resolvem; a varredura encontrou apenas
  placeholders/nomes de variáveis (nenhum valor real ou `.env`). O
  `.gitignore` cobre apenas artefatos de IDE/build/logs/`.env*` e o diretório
  local `/.maestri/`, sem esconder fontes/documentação/scripts.

## 9. Checklist de avaliação (`IAC-J04-001` / F05)

1. Abrir `TaskManager.groupproj` no Delphi IDE e confirmar os dois projetos no
   Project Manager (`AC-F05-001`).
2. Conferir pré-requisitos da seção 2 (Delphi, SQL Server, ODBC Driver 17,
   `sqlcmd`).
3. Aplicar os scripts SQL da seção 6 no banco configurado.
4. Configurar o ambiente do serviço conforme a seção 5 e iniciar o
   `TaskManager.Service.exe`; confirmar `GET /api/v1/tasks` e
   `GET /api/v1/statistics`.
5. Configurar `TASK_CLIENT_BASE_URL` (e `TASK_CLIENT_API_KEY` se o serviço
   exigir chave) e executar `TaskManager.Client.exe` (ou rodar pelo IDE).
6. No cliente: visualizar lista/estado vazio, criar tarefa, reabrir/atualizar
   lista, concluir/reabrir/excluir tarefa selecionada, tratar falhas com
   retry/refresh e abrir `Ver estatísticas` com valores atuais e retorno à
   lista.
7. Reiniciar serviço/cliente e confirmar que tarefas e estatísticas refletem os
   dados persistidos no SQL Server.
8. Evidências automatizadas: executar os testes das seções 8.1 e 8.2,
   incluindo `verify-f02.ps1` em banco de teste dedicado.

Mapa de critérios:

| Critério      | Onde atender/verificar                                                                                                                                                                  |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AC-F05-001`  | `TaskManager.groupproj` na raiz referencia `part-1-delphi-service-sql\src\TaskManager.Service.dproj` e `part-2-vcl-client\src\TaskManager.Client.dproj`; abrir no IDE/build pelo grupo. |
| `AC-F05-002`  | Este README (estrutura de dados na seção 4, pré-requisitos na 2, configuração segura na 5, setup/execução nas 6–7, testes na 8) e documentos referenciados das partes; sem segredos.    |
| `IAC-J04-001` | Checklist da seção 9 e scripts/testes das seções 8.1/8.2 executados com serviço + SQL Server + cliente reais em banco de teste isolado.                                                 |

## 10. Limitações e cuidados conhecidos

- **Janela de banco de testes:** os scripts E2E executam `TRUNCATE TABLE
dbo.Tasks` no banco de teste informado; use banco dedicado
  (`delphi_challenge_test`) e coordene com outros desenvolvedores/testadores
  antes de rodar enquanto o backend estiver em edição. Nunca aponte os scripts
  para `delphi_challenge`: as guardas rodam antes de qualquer SQL —
  `verify-f01.ps1` e `verify-f04.ps1` recusam `delphi_challenge` e bancos cujo
  nome não contenha `test` (padrão `delphi_challenge_test`), e
  `verify-f02.ps1` recusa `delphi_challenge` (padrão `delphi_challenge_test`).
  Ainda assim, informe `-Database delphi_challenge_test` ou outro banco
  dedicado de teste e coordene a janela.
- **TLS:** o serviço não termina TLS; em acesso remoto use proxy reverso TLS
  confiável e `https://` no cliente. Não há teste positivo/negativo contra um
  endpoint HTTPS real neste ambiente (sem proxy/certificado configurado); a
  validação nativa do WinHTTP/Schannel não foi desabilitada.
- **RESTRequest4Delphi no cliente:** o tag `v4.0.34` compila em Delphi 10.1
  Berlin com o motor padrão, mas o adaptador `RR4D_NETHTTP` upstream usa APIs
  mais novas de `TNetHTTPClient`; os patches locais mínimos (compatibilidade
  Berlin, cabeçalhos, UTF-8, sem redirect/cookies e validação TLS nativa) estão
  documentados em `part-2-vcl-client\vendor\restrequest4delphi\VERSION.md`.
- **Inspeção visual:** quando o Computer Use está desligado, a abertura visual
  do grupo no IDE e a interação manual com a janela VCL não podem ser
  automatizadas; os testes unitários, UI smoke em processo, build do grupo e
  execução real do executável cobrem a maior parte, mas a conferência visual
  final do IDE/UI deve ser feita pelo avaliador.
- **Win64:** builds/testes verificados em Win32 (plataforma alvo dos projetos);
  Win64 não foi compilado/testado nesta entrega.
- **Projetos de teste:** não fazem parte do `.groupproj` de aplicação; são
  abertos/compilados separadamente conforme a seção 8.
- **Sem cache/offline no cliente:** o serviço é a fonte única de verdade; falhas
  de rede são exibidas com recuperação explícita e não substituídas por dados
  locais.

## 11. Uso de IA e LLM no desenvolvimento

Vivemos em uma era onde o desenvolvimento de Software está extremamente acelerado e o uso de IA/LLMs para desenvolvimento de software parece não ter volta, sendo o novo padrão de mercado, e todos estamos nos adaptando a este já não tão novo cenário.

Dito isso, esse projeto foi desenvolvido com apoio de IA e desenvolvimento em modo agêntico. Os agentes utilizados foram:

| Agente                   | Responsabilidades                                                       | LLM Utilizada     |
| ------------------------ | ----------------------------------------------------------------------- | ----------------- |
| Orquestrador             | Orquestrar o fluxo de trabalho, conversando com todos os outros agentes | GPT 6.1 Terra     |
| Delphi Backend Developer | Responsável por toda a parte de backend (parte 1)                       | Deepseek 4.1 1214 |
| Delphi VCL Developer     | Responsável por toda a parte de frontend (parte 2)                      | Deepseek 4.1 1214 |
| Delphi Tester            | Responsável por toda a parte de testes (fullstack)                      | GLM 5.3           |
| Git Agent                | Responsável por commits e abertura de PRs                               | Deepseek 4.1 1214 |

Durante o desenvolvimento, toda a comunicação foi centralizada apenas com o orquestrador, que entendia as orientações e as repassava a seus agentes. Após o processamento, o status era comunicado de volta ao orquestrador, que conhecia todo o ciclo do desenvolvimento. Por isso o orquestrador precisa ser uma LLM com benchmark alto, e os desenvolvedores nem tanto, pois já recebem o trabalho bem explicado.

Foi utilizada também a técnica de PRD (Product Requirements Document), centralizando todos os requisitos do projeto do início ao fim. O desenvolvimento foi baseado no padrão RPI (Research - Plan - Implement), onde é feito uma pesquisa preliminar para determinar a melhor abordagem para resolver o problema, planeja-se e então executa a implementação.

Muito importante salientar que na minha opinião (Thiago), a IA é uma ferramenta de apoio fenomenal, mas precisa de um piloto apto a conduzí-la. Todo o código feito foi revisado antes de commits e PRs. Sou a favor do uso com responsabilidade.

## 12. Documentos de referência

- [`docs/PROJECT_PRD.md`](docs/PROJECT_PRD.md) — requisitos, jornadas e
  critérios de aceite.
- [`part-1-delphi-service-sql/README.md`](part-1-delphi-service-sql/README.md) —
  build, configuração, testes e limitações do serviço.
- [`part-1-delphi-service-sql/docs/API_CONTRACT.md`](part-1-delphi-service-sql/docs/API_CONTRACT.md)
  — contrato `/api/v1` (F01/F04).
- [`part-1-delphi-service-sql/docs/DATA_MODEL.md`](part-1-delphi-service-sql/docs/DATA_MODEL.md)
  — schema `dbo.Tasks`, transições e consultas de estatísticas.
- [`part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md`](part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md)
  — variáveis de ambiente, segurança de comunicação e checklist de produção.
- [`part-2-vcl-client/README.md`](part-2-vcl-client/README.md) — cliente VCL,
  arquitetura MVP, build, testes e limitações.
- [`part-2-vcl-client/docs/CONFIGURATION_AND_SECURITY.md`](part-2-vcl-client/docs/CONFIGURATION_AND_SECURITY.md)
  — configuração e segurança do cliente.
