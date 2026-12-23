# Part 2 — Cliente Delphi VCL (F02, F03 e F04)

Aplicação desktop Delphi VCL em `part-2-vcl-client` para as features **F02 —
View and add tasks**, **F03 — Change status and remove tasks** e **F04 — View
task statistics** do [`docs/PROJECT_PRD.md`](../docs/PROJECT_PRD.md), consumindo
exclusivamente a API `/api/v1` documentada em
[`part-1-delphi-service-sql/docs/API_CONTRACT.md`](../part-1-delphi-service-sql/docs/API_CONTRACT.md).

Escopo entregue:

**F02 — visualizar e adicionar tarefas**
- Lista de tarefas como superfície de entrada, exibindo **identidade (`id`),
  título, prioridade e status** (`AC-F02-001`), com atualização manual (botão
  `Atualizar` / `F5`).
- Estados de **carregando**, **lista vazia**, **lista preenchida** e **serviço
  indisponível** com mensagem explicativa e ação de **tentar novamente**
  (`AC-F02-001`, `J03`).
- Formulário de **nova tarefa** (`Nova tarefa` / `Ctrl+N`) com validação de
  título e prioridade, preservação dos valores digitados em erros de validação
  ou de serviço, possibilidade de correção/retry e retorno à lista atualizada
  somente após confirmação do serviço (`AC-F02-002`, `J01`).
- Nova tarefa é sempre criada como `PENDING` (status definido pelo serviço e
  exibido como "Pendente").

**F03 — alterar status e remover tarefas**
- Ações sobre a tarefa **selecionada** na lista: `Concluir tarefa`
  (`PENDING -> COMPLETED`), `Reabrir tarefa` (`COMPLETED -> PENDING`) e
  `Excluir tarefa` (também acessível pela tecla `Delete`), com estados
  habilitados conforme a seleção/status (`AC-F03-001`, `AC-F03-002`).
- Exclusão pede **confirmação** antes de chamar o serviço; cancelar não chama a
  API.
- A **identidade selecionada e a ação solicitada são preservadas** durante a
  operação, inclusive no retry após falha (mesmo que a seleção mude); a seleção
  também é restaurada por identidade após um refresh quando a tarefa continua
  existindo (`IAC-J02-001`).
- Após sucesso confirmado, a lista é **recarregada do serviço** e a barra de
  status informa a tarefa/ação (ex.: `Tarefa #3 concluída.`).
- Falhas não são apresentadas como sucesso: a lista anterior permanece visível
  com um banner de erro recuperável contendo **Tentar novamente** (mantém a
  tarefa/ação originais) e **Atualizar lista**. Tarefa inexistente (`404`) é
  explicada como removida/inexistente e oferece `Atualizar lista`
  (`AC-F03-002`, `IAC-J02-003`).
- Se a mutação for confirmada mas o refresh subsequente falhar, o estado de
  erro diferencia "ação concluída" de falha ao atualizar a lista.

**F04 — visualizar estatísticas das tarefas**
- Botão `Ver estatísticas` na lista (habilitado nos estados com lista pronta ou
  vazia; desabilitado enquanto carrega/atualiza ou quando o serviço está
  indisponível) abre a view modal de estatísticas a partir da lista.
- A view solicita **dados atuais ao serviço** a cada abertura e a cada retry
  (`GET /api/v1/statistics`), sem recalcular nem persistir métricas no cliente.
- Exibe os três valores do contrato (`AC-F04-001`, `AC-F04-002`):
  - **Total de tarefas** (`totalTasks`);
  - **Prioridade média das tarefas pendentes** (`averagePendingPriority`):
    número formatado quando disponível ou texto explícito
    **"Indisponível (não há tarefas pendentes)"** quando o serviço retorna
    `null` (nunca `0`);
  - **Concluídas nos últimos 7 dias** (`recentlyCompletedLast7Days`).
- Estados de **carregando**, **dados** e **erro de serviço** com
  `Tentar novamente`; `Voltar` (e `Esc`) retorna à lista preservando o estado
  atual e a possibilidade de continuar gerenciando tarefas. Fechar durante o
  carregamento é seguro (o callback atrasado é descartado pelo token de vida).

**Transversal**
- Operações de rede assíncronas fora da thread da UI, bloqueio de envio/refresh
  duplicado e proteção de ciclo de vida para callbacks atrasados.
- Configuração da conexão via variáveis de ambiente, sem segredos no
  repositório, com HTTPS obrigatório fora de loopback e chave de API opcional.
- Nenhuma persistência local de tarefas/estatísticas: o cliente apenas consulta
  o serviço.

**Redesign visual (referências `docs/dashboard.png` e `docs/nova_tarefa.png`)**
- Dashboard em tema claro com acento roxo, cabeçalho de status de conexão,
  cartões de estatísticas com dados reais da API (`GET /api/v1/statistics`),
  tabela com cabeçalho próprio e status em pills, estados vazios/erro/carregando
  e ações com hierarquia visual clara.
- Os três cartões do dashboard reutilizam `TTaskStatisticsPresenter` e são
  atualizados a cada carga/refresh/mutação da lista; exibem `—` enquanto
  carregam ou em erro, banner recuperável com `Tentar novamente` se apenas as
  estatísticas falharem e o texto explícito
  `Indisponível (não há tarefas pendentes)` quando a média é `null`.
- A view modal F04 (`Ver estatísticas`) e o formulário de nova tarefa foram
  reestilizados na mesma linguagem visual; nenhum campo ou comportamento foi
  adicionado além do escopo F02–F04.
- Correções de revisão: pills desenhadas com `Canvas` VCL e texto com fundo
  transparente (`SetBkMode`), sem caixas brancas no texto; botões, cartões,
  campos, ícones, barra de status e textos das forms usam componentes VCL
  nativos (`TButton`, `TPanel`, `TEdit`, `TImage`, `TStatusBar`, `TStaticText`)
  com aparência simplificada em relação ao tema plano original; a ponte MSAA
  mantém nomes acessíveis para campos (`Título`/`Prioridade`) e barra de status
  (`ROLE_SYSTEM_STATUSBAR`, nome sincronizado com `SimpleText`); os botões de
  fechar usam `Caption` nativo `Fechar`; os textos dinâmicos usam
  `TStaticText`/MSAA; dicas e subtítulo mantêm contraste ≥ 4,5:1 sobre o fundo
  real; confirmação de exclusão temática (`TTaskConfirmForm`), sem `MessageDlg`
  nativo, com literais acentuados em UTF-8 com BOM.
- Concorrência de estatísticas: `Retry` durante uma requisição em voo inicia
  nova operação (operation seed) e descarta a conclusão antiga; o refresh da
  lista nunca é descartado e não pinta cartões defasados após mutação.
- DPI: métricas de layout, linhas da lista, pills, ícones e controles nativos
  escalam a partir de 96 DPI (`UiScalePx`/`UiScaleFor`/`UiGetDPI`), incluindo
  tratamento de `WM_DPICHANGED`. A simulação in-process com `ScaleForPPI`
  (120/144 DPI) é apenas um teste de escalonamento interno e **não** constitui
  validação real de DPI; a validação em monitor Windows a 125%/150% permanece
  não executada e documentada como limitação.
- Apenas as referências visuais foram usadas: não foram incluídos campo de
  descrição, status "Em andamento", busca/filtros nem prioridade limitada a
  1..5; a prioridade continua inteira de `0` a `2147483647`.
- Layout responsivo a partir de `900x700`, com cartões, tabela e mensagens de
  erro se ajustando sem cortar o texto ou os botões de ação; o botão
  `Tentar novamente` do banner tem largura para o texto completo e o layout
  evita sobreposição com a mensagem em `1040x720` e `900x700`.

O grupo compartilhado e o handoff da **F05** ficam na raiz do repositório:
[`TaskManager.groupproj`](../TaskManager.groupproj) e
[`README.md`](../README.md). A Parte 1 não foi editada por esta entrega.

## 1. Estrutura do projeto

```text
part-2-vcl-client/
├── src/
│   ├── Domain/TaskManager.Client.Types.pas
│   ├── Application/
│   │   ├── TaskManager.Client.Ports.pas
│   │   ├── TaskManager.Client.Validation.pas
│   │   ├── TaskManager.Client.Views.pas
│   │   ├── TaskManager.Client.StatisticsDisplay.pas
│   │   ├── TaskManager.Client.ErrorMessages.pas
│   │   ├── TaskManager.Client.TaskListPresenter.pas
│   │   ├── TaskManager.Client.TaskEntryPresenter.pas
│   │   └── TaskManager.Client.TaskStatisticsPresenter.pas
│   ├── Infrastructure/
│   │   ├── TaskManager.Client.Config.pas
│   │   ├── TaskManager.Client.HttpTransport.pas
│   │   ├── TaskManager.Client.TaskApiClient.pas
│   │   ├── TaskManager.Client.ApiFactory.pas
│   │   └── TaskManager.Client.AsyncExecutor.pas
│   ├── UI/
│   │   ├── TaskManager.Client.Ui.Controls.pas
│   │   ├── TaskManager.Client.MainForm.pas / .dfm
│   │   ├── TaskManager.Client.TaskEntryForm.pas / .dfm
│   │   ├── TaskManager.Client.TaskStatisticsForm.pas / .dfm
│   │   └── TaskManager.Client.ConfirmForm.pas / .dfm
│   ├── TaskManager.Client.dpr
│   └── TaskManager.Client.dproj
├── vendor/
│   └── restrequest4delphi/
│       ├── LICENSE
│       ├── VERSION.md
│       └── src/                      # RESTRequest4Delphi v4.0.34 (motor RR4D_NETHTTP)
├── tests/
│   ├── TaskManager.Client.Tests.dpr / .dproj
│   ├── TaskManager.Client.Tests.Support.pas
│   ├── TaskManager.Client.Tests.Validation.pas
│   ├── TaskManager.Client.Tests.Config.pas
│   ├── TaskManager.Client.Tests.Api.pas
│   ├── TaskManager.Client.Tests.Presenters.pas
│   ├── TaskManager.Client.Tests.Statistics.pas
│   ├── TaskManager.Client.Tests.Async.pas
│   ├── TaskManager.Client.Tests.Transport.pas
│   ├── TaskManager.Client.Tests.Factory.pas
│   ├── TaskManager.Client.UiSmoke.dpr / .dproj
│   ├── TaskManager.Client.IntegrationTests.dpr / .dproj
│   ├── TaskManager.Client.Tests.Integration.pas
│   └── e2e/verify-f02.ps1
├── docs/CONFIGURATION_AND_SECURITY.md
├── .gitignore
└── README.md
```

## 2. Pré-requisitos e build

- Delphi instalado neste ambiente: compilador **Embarcadero Delphi 31.0**
  (instalação RAD Studio/BDS 18.0), VCL, DUnitX.
- **Dependência vendorizada:** `RESTRequest4Delphi` `v4.0.34`
  (`part-2-vcl-client\vendor\restrequest4delphi`, licença MIT, commit e
  patches em `VERSION.md`). O projeto usa o define `RR4D_NETHTTP` e o motor
  NetHTTP (`TNetHTTPClient`/`THTTPClient` do Delphi), que usa
  WinHTTP/Schannel no Windows; o build não precisa de Boss/internet. Não há
  dependência de DLLs OpenSSL no processo Delphi.
- Os `.dproj` de `src`, testes unitários, UI smoke e integração já incluem
  `..\vendor\restrequest4delphi\src` no `DCC_UnitSearchPath` e o define
  `RR4D_NETHTTP`.
- Para o E2E/integração: `sqlcmd`, SQL Server acessível (autenticação integrada
  do Windows por padrão) e o executável da Parte 1 já compilado.
- O grupo compartilhado está na raiz (`..\TaskManager.groupproj`) e referencia
  este projeto; os projetos também compilam isoladamente.

Build verificado neste ambiente (Win32 Debug e Release):

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\18.0'
$msbuild = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\MSBuild\Current\Bin\MSBuild.exe'

# Cliente
& $msbuild src\TaskManager.Client.dproj /t:Build /p:Config=Debug /p:Platform=Win32
& $msbuild src\TaskManager.Client.dproj /t:Build /p:Config=Release /p:Platform=Win32

# Testes unitários/contrato
& $msbuild tests\TaskManager.Client.Tests.dproj /t:Build /p:Config=Debug /p:Platform=Win32

# Smoke de UI (VCL em processo)
& $msbuild tests\TaskManager.Client.UiSmoke.dproj /t:Build /p:Config=Debug /p:Platform=Win32

# Testes de integração reais (cliente -> serviço)
& $msbuild tests\TaskManager.Client.IntegrationTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
```

Artefatos gerados (ignorados pelo `.gitignore`):

- `build\Win32\Debug\bin\TaskManager.Client.exe`
- `build\Win32\Release\bin\TaskManager.Client.exe`
- `build\Win32\Debug\tests\bin\TaskManager.Client.Tests.exe`
- `build\Win32\Debug\ui-smoke\bin\TaskManager.Client.UiSmoke.exe`
- `build\Win32\Debug\integration\bin\TaskManager.Client.IntegrationTests.exe`

### Executar o cliente

1. Inicie o serviço da Parte 1 (ex.: banco de teste
   `delphi_challenge_test`, porta padrão `8080`).
2. Configure o ambiente e execute o cliente:

```powershell
$env:TASK_CLIENT_BASE_URL = 'http://127.0.0.1:8080/api/v1'
# Opcional, somente se o serviço tiver TASK_API_KEY:
# $env:TASK_CLIENT_API_KEY = '<valor-fornecido-pelo-ambiente>'
.\build\Win32\Debug\bin\TaskManager.Client.exe
```

A lista é carregada ao abrir. Use `Atualizar` (`F5`) para recarregar e
`Nova tarefa` (`Ctrl+N`) para abrir o formulário de criação. `Enter` salva no
formulário e `Esc` cancela. O título deve ter de 1 a 200 caracteres após remover
espaços externos e não pode conter caracteres de controle; a prioridade é um
inteiro de `0` a `2147483647`.

Para a F03, selecione uma linha da lista:

- `Concluir tarefa` fica habilitado para tarefas `PENDING`;
- `Reabrir tarefa` fica habilitado para tarefas `COMPLETED`;
- `Excluir tarefa` (ou tecla `Delete`) fica habilitado para qualquer tarefa
  selecionada e pede confirmação;
- em falha, o banner de feedback oferece `Tentar novamente` (quando aplicável)
  e `Atualizar lista`.

Para a F04, use `Ver estatísticas` na barra de ações da lista. A view modal
consulta o serviço ao abrir, mostra os três agregados e `Voltar`/`Esc` retorna
à lista; em indisponibilidade, `Tentar novamente` busca dados atuais novamente.

Configuração, política de TLS e manuseio de segredos:
[`docs/CONFIGURATION_AND_SECURITY.md`](docs/CONFIGURATION_AND_SECURITY.md).

## 3. Arquitetura (MVP + portas/adaptadores)

- **Domain (`TaskManager.Client.Types`)**: DTOs `TTaskItem` e
  `TTaskStatistics`, status do contrato (`PENDING`/`COMPLETED`) e mensagens de
  erro de validação. Independente de VCL, WinHTTP e JSON.
- **Application/Ports**: `ITaskApi` (`ListTasks`, `CreateTask`,
  `ChangeTaskStatus`, `DeleteTask`, `GetStatistics`), `IAsyncExecutor`,
  `ILifetimeToken` e exceções tipadas (`ETaskApiException`,
  `ETaskApiValidationException`, `ETaskApiTransportException`,
  `ETaskApiProtocolException`).
- **Presenters**: `TTaskListPresenter`, `TTaskEntryPresenter` e
  `TTaskStatisticsPresenter` coordenam estado, validação, operações
  assíncronas, prevenção de duplicidade, retry e ações F03/F04. Não conhecem
  VCL, URLs, JSON nem WinHTTP; são testados com views/API/executor falsos.
  - `TTaskListPresenter` guarda o snapshot `FLastTasks` retornado pelo serviço
    para validar a identidade selecionada, preserva `TaskId/NewStatus` em
    `FFailedAction` para retry explícito e usa `ILifetimeToken` para descartar
    conclusões atrasadas.
  - `TTaskStatisticsPresenter` busca `GetStatistics` a cada abertura/retry,
    formata o resultado via `TaskManager.Client.StatisticsDisplay` (média
    `null` -> texto indisponível explícito) e descarta conclusões atrasadas.
- **Views**: contratos abstratos não-owning (`TTaskListView`, `TTaskEntryView`,
  `TTaskStatisticsView`). `TTaskListView` expõe seleção por identidade
  (`SelectedTaskId`/`SelectTask`), banner de erro/ação
  (`ShowActionError`/`ClearActionError`) e confirmação de exclusão
  (`ConfirmTaskDeletion`). As forms VCL usam pequenos adaptadores; a form nunca
  é dona do presenter com contagem de referência de interface. No `OnDestroy` a
  form chama `Deactivate` (invalida o token de ciclo de vida) antes de liberar
  presenter e adaptador.
- **Infrastructure**:
  - `Config`: leitura/validação de `TASK_CLIENT_*`, `DescribeSafe` sem segredo.
  - `HttpTransport`: `IHttpTransport`/`THttpTransport` usa a API
    `TRequest`/`IResponse` do `RESTRequest4Delphi` vendorizado (`v4.0.34`,
    motor `RR4D_NETHTTP`), com uma requisição/cliente por chamada. Mantém
    `Accept: application/json`, `X-API-Key` somente quando configurada,
    `Content-Type: application/json; charset=utf-8` em corpos, timeouts de
    conexão/resposta (`ConnectionTimeout`/`ResponseTimeout`), sem
    redirecionamento nem cookies, com validação TLS nativa do
    WinHTTP/Schannel. Métodos HTTP: `GET`, `POST`, `PATCH`, `DELETE`.
  - `ApiFactory`: `ITaskApiFactory` (Abstract Factory) e `TTaskApiFactory`
    (Factory Methods `NewTransport`/`NewTaskApi`) compõem a família de
    produtos REST a partir de `TClientSettings`: `CreateTransport`,
    `CreateTaskApi` e `CreateTaskApiFromSettings`. A fábrica valida URL base
    não vazia e timeouts positivos antes de criar o transporte, rejeita
    transporte nulo em `CreateTaskApi` e também rejeita produto nulo retornado
    por `NewTransport`/`NewTaskApi`; o `dpr` de produção obtém `ITaskApi`
    por `TTaskApiFactory.New.CreateTaskApiFromSettings(LSettings)`, sem
    instanciar `THttpTransport`/`TTaskApiClient` diretamente. A abstração fica
    em Infrastructure (onde vivem os adaptadores e `TClientSettings`), mantendo
    Application/Domain livres de Infrastructure/VCL e permitindo substituir a
    fábrica por um test double na composição de presenters/testes. O padrão foi
    escolhido por centralizar a criação do par transporte+API, garantir que
    ambos usem as mesmas configurações e tornar a composição substituível sem
    acoplar presenters a detalhes concretos.
  - `TaskApiClient`: serialização/desserialização estrita do contrato `/api/v1`
    (`GET /tasks`, `POST /tasks`, `PATCH /tasks/{id}/status`,
    `DELETE /tasks/{id}`, `GET /statistics`), validação de resposta (inclui id/
    status retornados em `PATCH` e tipos de `totalTasks`/`averagePendingPriority`
    número ou `null`/`recentlyCompletedLast7Days`) e mapeamento dos erros
    documentados para exceções e mensagens seguras.
  - `AsyncExecutor`: executa trabalho em thread anônima e sempre enfileira a
    conclusão na thread principal (`TThread.Queue`).
- **UI**:
  - `Ui.Controls`: constantes do tema, helpers de DPI e escala, desenho dos
    ícones vetoriais usado por `TImage`/`TImageList` e pontes MSAA para os
    controles nativos. Os DFMs usam apenas controles VCL nativos
    (`TPanel`, `TImage`, `TButton`, `TEdit`, `TStatusBar`, `TStaticText`),
    sem dependências externas e sem pacote design-time.
  - `MainForm`: cabeçalho com status de conexão, URL segura e modo de chave;
    três cartões de estatísticas reais (`Total de tarefas`, `Prioridade média`,
    `Concluídas em 7 dias`) com estados de carregamento/erro+retry; botões
    `Atualizar (F5)` e `Nova tarefa (Ctrl+N)`; barra de ações F03/F04
    (`Concluir tarefa`, `Reabrir tarefa`, `Excluir tarefa`,
    `Ver estatísticas`); banner de feedback de ação com `Tentar novamente`/
    `Atualizar lista`; `TListView` em modo relatório (ID, Título, Prioridade,
    Status) com cabeçalho próprio, linhas desenhadas pelo formulário e pills de
    status com texto transparente; painel de estado vazio/erro/carregando com
    ação contextual; barra de status temática. O layout é recalculado em
    `FormResize`/mudanças de estado/DPI e o estado ocupado desabilita ações
    conflitantes.
  - `TTaskListPresenter.OnRefreshStarted`: evento opcional disparado no início
    de cada carga/refresh da lista para o formulário solicitar estatísticas
    atuais ao mesmo tempo, sem alterar portas ou contratos da API;
    `TTaskStatisticsPresenter.Retry` supersede uma requisição em voo via
    operation seed.
  - `TaskEntryForm`: modal sem borda com `Título`, `Prioridade` (`TEdit` nativo
    com nomes acessíveis), dicas de regras com contraste adequado, status inicial
    "Pendente (definido pelo serviço)", erros por campo e erro geral,
    `Salvar`/`Cancelar` e indicador "Salvando...". `Enter` salva, `Esc`/fechar
    cancela, erros de campo somem ao editar; bloqueia fechamento/cancelamento
    durante o salvamento e preserva os textos em erro.
  - `TaskStatisticsForm`: modal somente leitura com `Total de tarefas`,
    `Prioridade média das tarefas pendentes` (número ou
    `Indisponível (não há tarefas pendentes)`) e
    `Concluídas nos últimos 7 dias`, estados carregando/erro+retry, `Voltar`.
    Não altera a lista nem persiste dados locais.
  - `ConfirmForm`: modal temático de confirmação de exclusão com botões
    `Cancelar`/`Excluir tarefa`; `MainForm.ConfirmTaskDelete` usa o callback
    opcional de confirmação (usado pelo smoke de UI) quando injetado e, no
    fluxo real, abre `TTaskConfirmForm`.
  - Após `mrOk` da entrada, a lista principal é recarregada do serviço; se a
    criação foi confirmada mas a atualização da lista falhar, o estado de erro
    diferencia "tarefa criada" de falha de refresh.

### Controles VCL nativos e design-time

As quatro forms (`MainForm`, `TaskEntryForm`, `TaskStatisticsForm` e
`ConfirmForm`) usam somente componentes VCL nativos nos DFMs: `TPanel`
(cartões e campos), `TImage` (ícones vetoriais renderizados em bitmap),
`TButton` (com `TImageList` para ícones), `TEdit`, `TStatusBar` e
`TStaticText`. Por isso o designer do Delphi 10.1 Berlin abre os formulários
diretamente, sem pacote design-time instalado e sem avisos de classe não
encontrada. Os componentes e comportamentos originais dos DFMs foram
preservados; nenhum pacote em `packages/` é necessário.

**Simplificações visuais assumidas:** os cartões perderam cantos arredondados e
os botões usam a aparência nativa do Windows em vez das cores planas e do
hover/pressed customizados. Os ícones vetoriais continuam sendo desenhados em
runtime dentro de `TImage`/`TImageList`; no designer os `TImage` aparecem
vazios porque o bitmap é gerado no `FormCreate`.

**Acessibilidade:** nomes acessíveis dos campos (`Título`/`Prioridade`) e da
barra de status (nome/valor seguindo `SimpleText`) são mantidos por uma ponte
MSAA instalada em runtime sobre os controles nativos; os botões de fechar usam
`Caption = 'Fechar'` nativo, os demais botões expõem o próprio `Caption` e os
textos dinâmicos usam `TStaticText`/MSAA nativo.

### Grupo de projetos e handoff (F05)

- O grupo [`TaskManager.groupproj`](../TaskManager.groupproj) na raiz referencia
  `part-1-delphi-service-sql\src\TaskManager.Service.dproj` e
  `part-2-vcl-client\src\TaskManager.Client.dproj`, ambos com saídas em `build\`
  próprios.
- Pré-requisitos, estrutura de dados, configuração segura e passos de execução
  consolidados estão no [`README.md`](../README.md) da raiz; os projetos de teste
  continuam fora do grupo de aplicação.

## 4. Testes e evidências executadas

Ambiente: Windows, Delphi 31.0 (RAD Studio/BDS 18.0), Win32, SQL Server local
`localhost`, banco isolado `delphi_challenge_test`, serviço Parte 1 em porta
dedicada (`18083` nos testes automatizados e `18085` na validação visual).

### 4.1 Testes unitários/contrato (DUnitX, sem rede/banco)

Comando:

```powershell
.\build\Win32\Debug\tests\bin\TaskManager.Client.Tests.exe
```

Cobertura: validação de entrada, configuração (`TASK_CLIENT_*`, TLS/loopback,
`DescribeSafe`), transporte `RESTRequest4Delphi`/`RR4D_NETHTTP` real em
loopback local (cabeçalhos `Accept`/`X-API-Key`/`User-Agent`, ausência de
`Accept-Encoding: utf-8`, `Set-Cookie` sem armazenamento/reenvio, corpo JSON
UTF-8 em `POST`/`PATCH`, `DELETE` 204, status/erro não-2xx mapeado,
redirecionamento não seguido, erro de rede seguro sem vazar chave e método não
suportado), factory `ITaskApiFactory`/`TTaskApiFactory` (criação real de
transporte/API a partir de `TClientSettings`, propagação de URL/chave/timeouts
até a requisição real, rejeição de URL base vazia/timeouts inválidos e
transporte nulo, override do Factory Method `NewTransport` retornando produto
nulo/valido, override de `NewTaskApi` retornando produto nulo/valido e fábrica
falsa substituindo a real na composição de um presenter), cliente
HTTP/JSON (serialização UTF-8/escapes, interpretação
estrita de tarefas/estatísticas, `PATCH` de status com verificação de id/status
retornados, `DELETE`, `GET /statistics` com média número/`null`, códigos de
erro/detalhes de validação, protocolo inválido, falha de transporte),
presenters F02 (lista, vazio, erro/retry, refresh duplicado, descarte de
conclusão atrasada, criação validada/sucesso/falha com preservação/retry,
validação do serviço por campo, cancelar, duplicidade), F03 (concluir/reabrir,
confirmação/cancelamento de exclusão, refresh por identidade/seleção
preservada, falha de ação sem falso sucesso, retry mantendo identidade/ação após
mudança de seleção, `404` com refresh, falha de refresh após ação confirmada,
falha inesperada genérica, desativação durante ação), F04 (formatação de
número/`null` indisponível, carregamento assíncrono, retry com dados atuais,
duplicidade de `LoadStatistics`, retry durante requisição em voo supersedendo a
operação antiga, fechamento durante carregamento, falha de executor/erro
genérico) e executor assíncrono.

Resultado verificado: **115 testes encontrados, 115 passaram, 0 falharam,
0 erros, 0 vazamentos** (96 de API/presenters/config/async + 9 do adaptador
`THttpTransport`/RESTRequest4Delphi em loopback real + 10 da factory
`ITaskApiFactory`/`TTaskApiFactory`).

### 4.2 Smoke de UI VCL em processo

Comando:

```powershell
.\build\Win32\Debug\ui-smoke\bin\TaskManager.Client.UiSmoke.exe
```

Carrega as forms/DFM reais e verifica com duplos síncronos e executor
enfileirado:

- F02: estado vazio, listagem com ID/título/prioridade/status
  (`Pendente`/`Concluída`), estado de serviço indisponível + `Tentar novamente`,
  validação do formulário com preservação de entrada, erro de serviço com retry
  até sucesso, cancelar, retornos modais `mrOk`/`mrCancel`.
- F03: habilitação contextual de `Concluir`/`Reabrir`/`Excluir`, conclusão e
  reabertura com refresh e seleção preservada, falha de ação com banner sem
  sucesso falso, retry mantendo identidade/ação originais após mudança de
  seleção, `404` sem retry cego e com `Atualizar lista`, exclusão confirmada,
  exclusão cancelada sem chamar a API, layout do banner de feedback.
- F04/dashboard: cartões do dashboard preenchidos com os valores reais da API a
  cada carga/refresh; estado de carregamento com placeholders `—` e duas
  requisições agendadas (lista + estatísticas); erro apenas nas estatísticas
  mantém a lista visível e oferece `Tentar novamente`; média nula exibida como
  `Indisponível (não há tarefas pendentes)`; botão `Ver estatísticas`
  habilitado/desabilitado conforme estado da lista, abertura modal a partir da
  lista com busca de dados atuais e retorno preservando a lista, exibição dos
  três valores, média numérica e média nula, erro de serviço com
  `Tentar novamente` buscando dados atuais e `Voltar` disponível.
- Acessibilidade/teclado: os `TButton` nativos expõem nome/papel
  `ROLE_SYSTEM_PUSHBUTTON` via MSAA/UIA, estado focado/desabilitado e ação
  padrão; os campos `TEdit` e a barra de status recebem nomes explícitos pela
  ponte MSAA (`Título`/`Prioridade`, papel `ROLE_SYSTEM_STATUSBAR` e nome
  sincronizado com `SimpleText`); os botões de fechar expõem `Caption` nativo
  `Fechar`; os `TStaticText` expõem os textos dinâmicos reais de estado, erro,
  validação, valores e confirmação; os botões visíveis das forms reais são
  verificados no smoke. O anel de foco visual customizado dos botões planos
  foi substituído pelo foco nativo do Windows; os testes de contraste do anel
  customizado permanecem cobrindo apenas o controle legado.
- Concorrência: estatísticas antigas pendentes durante mutação/refresh são
  descartadas e os cartões só recebem a resposta nova, sem perder o refresh.
- Renderização da pill: bitmap real do `TListView` via `PaintTo` confirma pill
  preenchida e ausência de pixels brancos dentro da área de texto concluída
  nos estados normal e selecionado.
- DPI/layout: simulação in-process com `ScaleForPPI` em 120 e 144 DPI verifica
  cartões, colunas e controles (não é validação real de monitor); banner de
  erro mantém `Tentar novamente` completo e sem sobreposição em `1040x720` e
  `900x700`.
- Diálogo de confirmação temático: retorno `mrYes`/`mrNo`, textos de
  identidade da tarefa e literais acentuados preservados; labels acessíveis.

Resultado verificado: **24 cenários passaram** (`UI smoke passed`).

Validação visual real do redesign (entrega inicial, anterior às correções de
revisão): o executável real `TaskManager.Client.exe` foi iniciado contra o
serviço real (`delphi_challenge_test`, porta isolada `18085`) e operado por
automação Win32 sobre a janela real (cliques nos botões, preenchimento dos
campos, abertura do modal de estatísticas e redimensionamento para `900x700`).
Foram capturados e inspecionados screenshots de: dashboard com dados reais,
formulário de nova tarefa (vazio, com erros de validação e preenchido),
estatísticas, dashboard atualizado após criar tarefa pela UI, layout
responsivo, média indisponível, estado vazio e estado de serviço indisponível
(incluindo banner de estatísticas e mensagem completa em `900x700`). A criação
da tarefa pela UI foi confirmada pela API e o banco de teste foi limpo ao
final. Após as correções dos achados de revisão, os arquivos foram liberados
para nova validação visual independente do Tester; as evidências acima são
históricas da primeira entrega do redesign.

### 4.3 Integração real cliente → serviço → SQL Server (E2E)

Pré-requisito: serviço Parte 1 compilado (com F04 disponível para os testes
reais de estatísticas) e banco de teste. O script recusa executar contra
`delphi_challenge`, usa somente `delphi_challenge_test` (ou outro banco de teste
informado), tronca `dbo.Tasks` apenas nesse banco e sobe um processo próprio do
serviço em porta dedicada.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\e2e\verify-f02.ps1
```

Cobertura real (composição via `TTaskApiFactory`/`RESTRequest4Delphi` +
`TTaskApiClient` contra o serviço F01 real + SQL Server):

- F02: lista vazia, criação/lista, trim/Unicode, validação do serviço, falha de
  transporte e persistência SQL; restart do serviço e leitura persistida por
  novo processo.
- F03: ciclo `PENDING -> COMPLETED -> PENDING` no mesmo id com timestamps e
  listagem atualizada (AC-F03-001), exclusão removendo da lista e `404
  NOT_FOUND` em exclusão/alteração repetida (AC-F03-002/IAC-J02-003), falha de
  transporte para ações sem sucesso falso.
- F04: o script detecta automaticamente `GET /api/v1/statistics` (HTTP 200) e
  executa os testes reais; se o endpoint ainda retornar `404`, os testes reais
  F04 são ignorados naquela execução (o cliente F04 fica coberto pelos testes
  unitários/UI smoke). Quando disponível, valida em banco vazio:
  `totalTasks=0`, média indisponível (`null`, nunca zero) e
  `recentlyCompletedLast7Days=0`; cria pendente prioridade 8 -> total 1/média
  8/recentes 0; conclui -> média indisponível/recentes 1; reabre -> média 8/
  recentes 0; conclui novamente -> recentes 1; exclui -> 0/indisponível/0.
  Também compara `totalTasks`, média pendente e recentes calculados a partir da
  listagem real do serviço após mutações e testa falha de transporte.
- Modo com `TASK_API_KEY` efêmera repetindo os fluxos autenticados.
- Resultado verificado no ambiente (backend F04 já disponível durante a
  execução): **E2E PASS**, com **29 execuções de teste de integração
  aprovadas** (`1` lista vazia + `1` estatísticas em banco vazio + `11`
  open-auth F02/F03/F04 + `5` após restart + `11` keyed-auth F02/F03/F04),
  persistência SQL confirmada, chave efêmera ausente do log do serviço e banco
  de teste limpo ao final (0 tarefas). Reexecução após o redesign visual
  (`-Port 18085`, banco `delphi_challenge_test`): **29/29 execuções aprovadas**,
  banco limpo (0 tarefas) e nenhum processo de serviço/cliente remanescente.

Observação: o E2E foi executado contra o executável atual da Parte 1 sem editar
o backend; usa o contrato público documentado. **Nota de coordenação:** não
executar testes destrutivos em `delphi_challenge_test` sem coordenação prévia da
janela com o backend/tester; se o transporte/backend mudar posteriormente, basta
reexecutar o script.

## 5. Rastreabilidade dos critérios e jornadas

| Critério/Jornada | Implementação | Evidência executada |
| --- | --- | --- |
| **AC-F02-001** — lista exibe todas as tarefas com identidade, título, prioridade e status; estado vazio. | `MainForm` (`TListView` com colunas ID, Título, Prioridade, Status) + `TTaskListPresenter` / `ShowEmpty` + `TaskApiClient.ListTasks`. | Unitários de presenter, testes de API, UI smoke (vazio/tarefas), integração real e E2E. |
| **AC-F02-002** — entrada válida cria tarefa `PENDING` com título e prioridade; entrada inválida identifica o problema e permite correção. | `TaskEntryForm` + `TTaskEntryPresenter` + `Validation` + `TaskApiClient.CreateTask`. | Unitários de validação/presenter, UI smoke, integração real e E2E com persistência SQL. |
| **AC-F03-001** — tarefa listada muda para o estado pendente/concluído solicitado. | `MainForm` ações `Concluir tarefa`/`Reabrir tarefa` + `TTaskListPresenter.ChangeSelectedTaskStatus` + `TaskApiClient.ChangeTaskStatus` (`PATCH /tasks/{id}/status`, confere id/status retornados) + refresh. | Unitários de API/presenter (ciclo, id/status preservados, seleção restaurada), UI smoke (concluir/reabrir + status na lista), integração real e E2E (ciclo no mesmo id). |
| **AC-F03-002** — remoção da tarefa listada deixa de exibi-la; falha é reportada e permite retry/refresh. | `Excluir tarefa`/`Delete` com confirmação + `TTaskListPresenter.DeleteSelectedTask` + `TaskApiClient.DeleteTask` (`DELETE /tasks/{id}`) + banner de erro/retry/refresh. | Unitários de API/presenter (204, confirmação/cancelamento, falha sem sucesso falso, retry com identidade preservada, `404` + refresh), UI smoke (exclusão confirmada/cancelada, falha/retry, `404`), integração real e E2E (exclusão + `404`). |
| **AC-F04-001** — com tarefas persistidas de status/prioridades/tempos conhecidos, estatísticas retornam total, média das pendentes e contagem de concluídas nos últimos 7 dias. | Cartões do dashboard e `TaskStatisticsForm` + `TTaskStatisticsPresenter` + `TaskApiClient.GetStatistics` (`GET /statistics`) exibindo os valores prontos do serviço; nenhum cálculo local. | Testes unitários de API/presenter/display, UI smoke (dashboard + abertura/valores/retorno), integração real F04 (banco vazio, criar/concluir/reabrir/concluir/excluir e comparação com listagem), E2E e screenshots reais. |
| **AC-F04-002** — sem tarefas pendentes, média exibida explicitamente como indisponível; contagem sem tarefas qualificadas é zero. | `TaskApiClient` representa `averagePendingPriority: null` como ausência de média; `StatisticsDisplay` usa `Indisponível (não há tarefas pendentes)` e mantém zero para contagens. | Unitários de API/display/presenter (null vs zero real), UI smoke (dashboard + modal com texto indisponível e zeros), integração real F04 (concluir todas -> média indisponível; banco vazio -> total 0/recentes 0) e screenshots reais. |
| **IAC-J02-001** — múltiplas tarefas listadas; alterar/remover uma afeta a identidade selecionada e a lista atualizada mostra o resultado. | Captura de `SelectedTaskId`, snapshot `FLastTasks`, retry com `FFailedAction`, seleção restaurada por id após refresh. | Unitários de presenter (inclui retry após mudar seleção), UI smoke (seleção/identidade/lista atualizada) e integração/E2E. |
| **IAC-J02-003** — tarefa sumiu ou serviço falha: operador vê erro e pode retornar/atualizar ou tentar novamente; estatísticas com erro permitem retry/retorno. | Banner `ShowActionError` com `Tentar novamente`/`Atualizar lista`; `404` sem retry cego; view de estatísticas com estado de erro + `Tentar novamente` + `Voltar`. | Unitários (`404`, falha de transporte, retry/refresh, erro/retry de estatísticas), UI smoke (`404`/banner/refresh, erro/retry/voltar estatísticas), integração real (`404`, serviço ausente) e E2E. |
| **J01/J03 (F02)** — criar/retornar à lista; abrir/atualizar após reinício; indisponível com retry; sem dados locais. | Fluxo modal + refresh do serviço; estado de erro + retry; sem persistência local. | Unitários de presenter/API, UI smoke, integração/E2E após restart e ausência de dados locais. |
| **Configuração segura sem segredos** | `TaskManager.Client.Config` + `docs/CONFIGURATION_AND_SECURITY.md`; HTTPS fora de loopback; chave só via ambiente. | Testes de config/`DescribeSafe`, E2E com chave efêmera sem vazamento em log/mensagem, teste de `401` para chave errada/ausente. |

## 6. Limitações e escopo

- **F05** está implementada na raiz (`TaskManager.groupproj` e `README.md`);
  este documento mantém o detalhamento específico do cliente.
- **TLS real não exercitado contra endpoint HTTPS:** o cliente usa a validação
  nativa do WinHTTP/Schannel via `RESTRequest4Delphi`/`RR4D_NETHTTP` e recusa
  `http://` remoto; o ambiente de teste não possuía
  proxy/certificado TLS configurado para um teste positivo/negativo real de
  certificado. Isso deve ser validado quando houver um endpoint HTTPS no
  ambiente/handoff.
- **RESTRequest4Delphi vendorizado:** o upstream `v4.0.34` compila em Berlin
  com o motor padrão, mas seu adaptador `RR4D_NETHTTP` usa APIs mais novas de
  `TNetHTTPClient` e permite certificado/redirect inseguros por padrão; os
  patches locais mínimos para Berlin, segurança (sem redirect/cookies,
  validação TLS nativa), cabeçalhos e erro síncrono estão documentados em
  `vendor\restrequest4delphi\VERSION.md`. O motor padrão REST.Client foi
  descartado porque no Berlin o `IRequest` do RR4D não expõe timeouts de
  conexão/resposta separados nem desativação de redirect. O timeout de resposta
  é mapeado para `ResponseTimeout` do `TNetHTTPClient`; neste ambiente Windows
  um servidor loopback lento não foi interrompido pelo timeout de 1 s mesmo no
  `THTTPClient` legado, então o corte temporal não é assertado em teste de
  unidade (o mapeamento e os erros de rede são cobertos).
- **Inspeção visual/DPI:** o recurso Computer Use permaneceu desligado; a
  validação visual/interativa inicial foi feita por automação Win32 sobre o
  executável real em 100% (`1040x720` e mínimo `900x700`). O escalonamento
  interno é exercitado em processo pelo UI smoke com `ScaleForPPI` em 120 e
  144 DPI (125%/150%), mas isso **não é validação real de DPI**: o executável
  não tem manifest DPI (`Manifest_File=None`, awareness 0, system DPI 96 no
  ambiente) e a validação real em monitores Windows com escala 125%/150%
  permanece não executada e claramente pendente. A inspeção visual humana dos
  novos estados (pills normal/selecionada, foco, confirmação temática) e a
  validação UIA externa sobre o executável real permanecem para a janela
  independente do Tester. A caixa modal nativa `MessageDlg` foi substituída
  por `TTaskConfirmForm`.
- **Win64:** build e testes foram executados em Win32 (plataforma alvo do
  projeto); Win64 não foi compilado/executado nesta etapa.
- **Idioma:** interface em português (pt-BR); mensagens detalhadas de validação
  retornadas pelo serviço em casos raros de divergência permanecem no texto do
  contrato (inglês), enquanto os erros conhecidos de transporte/HTTP são
  traduzidos para mensagens claras.
- **Sem cache/offline:** uma falha de atualização de lista limpa a lista e mostra
  o estado de erro; uma falha de ação mantém a última lista visível com banner
  explícito de erro e nunca altera a lista localmente como se tivesse sucesso;
  estatísticas são sempre solicitadas ao serviço ao abrir/retry.

## 7. Handoff / status

- Backend (`part-1-delphi-service-sql`) não foi modificado por esta entrega.
- Migração do transporte HTTP do cliente para `RESTRequest4Delphi` `v4.0.34`
  vendorizado (`RR4D_NETHTTP`) concluída na branch
  `feature/F02-restrequest4delphi-client`; nenhum commit/push realizado.
- Factory Method/Abstract Factory (`ITaskApiFactory`/`TTaskApiFactory`)
  implementada em `Infrastructure/TaskManager.Client.ApiFactory.pas`; o
  composition root `TaskManager.Client.dpr` e os testes de integração obtêm
  `ITaskApi` pela fábrica, e os testes unitários usam fábrica falsa para compor
  presenters sem serviços reais.
- Validação executada após a migração e a factory: cliente Debug/Release
  Win32, testes unitários (115/115), UI smoke (24/24), testes de integração
  reais e E2E `verify-f02.ps1` (29/29 execuções de integração) com SQL Server
  de teste, persistência SQL confirmada e banco de teste limpo ao final.
