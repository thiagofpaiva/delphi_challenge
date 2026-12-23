# Contrato da API — F01 (`/api/v1`)

Versão inicial da API do serviço de tarefas. Todas as rotas de tarefas ficam sob
`/api/v1`. Versões futuras da API devem usar prefixos próprios (por exemplo,
`/api/v2`), sem alterar o contrato abaixo.

- URL local padrão: `http://127.0.0.1:8080/api/v1`
- Formato: JSON codificado em UTF-8.
- Requisições `POST` e `PATCH` devem enviar `Content-Type: application/json`
  (parâmetros como `; charset=utf-8` são aceitos).
- Transporte: o serviço usa o framework **Horse 3.3.17** (provider
  Console/Indy, roteador radix) com rotas reais sob `/api/v1` e middleware
  Horse para autenticação, limite de corpo, cabeçalhos de segurança e
  mapeamento de erros. O parser HTTP/1.1, limites de linha/cabeçalho,
  decodificação chunked e trailers são responsabilidade do Indy/Horse; não há
  mais o parser customizado com garantias estritas de framing do host anterior.
- Tamanho máximo do corpo da API: **65.536 bytes**, verificado pelo middleware
  Horse (`413 PAYLOAD_TOO_LARGE`) **após o Indy/Horse receber e bufferizar a
  requisição**; o controller também rejeita o corpo antes do parser JSON. Um
  `Content-Length` ou chunked acima do limite com o corpo realmente enviado
  recebe `413`; não há garantia de rejeição antes da leitura/alocação do corpo.
- Timeouts e conexões: `TASK_HTTP_READ_TIMEOUT_SECONDS` é configurada em
  segundos (`1`–`120 s`) e convertida pelo adaptador para milissegundos
  (`segundos × 1000`) antes de ser atribuída ao timeout de leitura de socket do
  provider Indy (`THorseProvider.ReadTimeout`, em ms; ex.: padrão 10 s →
  10.000 ms). Não é um deadline global por requisição; requisições
  lentas/parciais podem ter a conexão encerrada pelo provider sem resposta HTTP
  JSON (não há mais `408
  REQUEST_TIMEOUT` garantido). `TASK_HTTP_WRITE_TIMEOUT_SECONDS` é aceito e
  validado na configuração, mas o provider Console/Indy do Horse 3.3.17 não
  expõe um hook público para aplicá-lo (permanece o comportamento padrão de
  envio do Indy). `TASK_HTTP_MAX_CONNECTIONS` é repassado ao limite de conexões
  do Horse/Indy; conexões excedentes são encerradas no nível do provider sem
  corpo JSON `503 SERVICE_UNAVAILABLE`. O serviço fica saudável novamente após
  a liberação das conexões. O backlog de escuta é 128 e o keep-alive é
  desabilitado (`Connection: close`, uma requisição por conexão).
- Cabeçalhos e chunked: nomes/valores e trailers são interpretados pelo Indy;
  a aplicação não impõe rejeição estrita de espaço antes dos dois-pontos,
  cabeçalhos duplicados, CTL em valores ou trailers malformados/proibidos.
  Exemplos observados: `Content-Length : N` é recusado pelo Indy com `411
  Length Required` sem corpo JSON; `Content-Length` duplicado com o mesmo valor
  e valores de cabeçalho com CTL podem ser aceitos pelo Indy e chegar à
  validação da API; trailers chunked malformados ou que tentem redefinir
  campos são ignorados pelo Indy e não são rejeitados pela aplicação. Um
  `Transfer-Encoding` desconhecido pode ser recusado pelo próprio Indy com
  `400` sem envelope JSON. `Expect: 100-continue` e valores desconhecidos de
  `Expect` não recebem tratamento específico da aplicação (não há `417
  EXPECTATION_FAILED` garantido); o corpo é processado normalmente quando
  enviado.
- Limite de aninhamento JSON: **32 níveis**, verificado por varredura iterativa
  antes do parser `System.JSON`, respeitando strings e escapes (`\"`, `\\`).
  Exceder o limite retorna `400 VALIDATION_ERROR` com `details[{ "field":
  "body", ... }]`; o processo não é encerrado por stack overflow.
- Caminhos são roteados pelo Horse/radix router sem decodificar `%XX`: `%3F`
  não vira separador de query (`/api/v1/tasks%3F...` não casa com
  `/api/v1/tasks`). Apenas um `?` literal separa a query string antes do
  roteamento. Rotas reais registradas: `GET/POST /api/v1/tasks`,
  `GET/DELETE /api/v1/tasks/:id`, `PATCH /api/v1/tasks/:id/status` e
  `GET /api/v1/statistics`; caminhos desconhecidos/inválidos e métodos não
  permitidos são delegados ao controller/tratamento padronizado (incluindo
  `Allow` no `405`).
- Autenticação opcional: quando `TASK_API_KEY` está configurada no serviço,
  todas as requisições devem enviar o cabeçalho `X-API-Key: <valor>`. O
  middleware Horse verifica a chave antes do roteamento/controller e do parser
  JSON, sem expor a chave em respostas ou logs. Como o Indy bufferiza o corpo
  antes de executar o middleware, a verificação **não ocorre antes da leitura
  do corpo pelo transporte**; ainda assim, uma requisição sem chave recebe
  `401 UNAUTHORIZED` mesmo com corpo acima do limite, e com a chave correta o
  limite de corpo retorna `413`. Quando a variável não está definida, a
  autenticação fica desabilitada para desenvolvimento local.
- Cabeçalhos de segurança: respostas da API (incluindo erros JSON) recebem
  `Cache-Control: no-store` e `X-Content-Type-Options: nosniff` pelo middleware
  Horse.
- Estatísticas (`/api/v1/statistics`) estão implementadas na **F04** com
  agregação real no SQL Server; o contrato está na seção 4.

## 1. Recurso `Task`

| Campo | Tipo JSON | Descrição |
| --- | --- | --- |
| `id` | inteiro | Identidade gerada pelo SQL Server (`INT IDENTITY`, > 0). |
| `title` | string | Título obrigatório. O serviço remove espaços externos; após o `trim` deve ter 1–200 caracteres e não pode conter caracteres de controle (`U+0000`–`U+001F`). |
| `priority` | inteiro | Inteiro de 32 bits não negativo: `0` a `2147483647`. Frações, expoentes e strings não são aceitos. |
| `status` | string | `PENDING` ou `COMPLETED` (maiúsculas, sensível a caixa). Toda tarefa nova inicia em `PENDING`. |
| `completedAt` | string ou `null` | Timestamp UTC da transição mais recente para `COMPLETED`, no formato `yyyy-MM-ddTHH:mm:ss.fffZ` (ex.: `2026-12-22T14:37:55.598Z`), ou `null` quando `PENDING`. Gerenciado exclusivamente pelo serviço. |

Exemplo de tarefa:

```json
{
  "id": 1,
  "title": "Revisar contrato",
  "priority": 2,
  "status": "COMPLETED",
  "completedAt": "2026-12-22T14:37:55.598Z"
}
```

### Regras de transição de status

A transição é aplicada atomicamente no SQL Server (`SYSUTCDATETIME()`):

| Status atual | Novo status | Efeito em `completedAt` |
| --- | --- | --- |
| `PENDING` | `COMPLETED` | Define `SYSUTCDATETIME()` (UTC). |
| `COMPLETED` | `PENDING` | Limpa para `NULL`. |
| `COMPLETED` | `COMPLETED` | Mantém o timestamp existente (idempotente). |
| `PENDING` | `PENDING` | Mantém `NULL` (defensivo). |

Completar novamente depois de voltar para `PENDING` estabelece um novo
`completedAt`.

## 2. Rotas

| Método | Rota | Sucesso | Descrição |
| --- | --- | --- | --- |
| `GET` | `/api/v1/tasks` | `200 OK` | Lista todas as tarefas persistidas, ordenadas por `id` crescente. Retorna `[]` quando não há tarefas. |
| `POST` | `/api/v1/tasks` | `201 Created` | Cria uma tarefa. Corpo: `{"title":"...","priority":0}`. Retorna a tarefa criada e o cabeçalho `Location: /api/v1/tasks/{id}`. `status`/`completedAt` são definidos pelo servidor. |
| `GET` | `/api/v1/tasks/{id}` | `200 OK` | Retorna uma tarefa ou `404 NOT_FOUND`. |
| `PATCH` | `/api/v1/tasks/{id}/status` | `200 OK` | Altera o status. Corpo: `{"status":"PENDING"}` ou `{"status":"COMPLETED"}`. Retorna a tarefa atualizada. |
| `DELETE` | `/api/v1/tasks/{id}` | `204 No Content` | Remove fisicamente a tarefa. Sem corpo de resposta. `404` se não existir. |
| `GET` | `/api/v1/statistics` | `200 OK` | Retorna os agregados atuais das tarefas persistidas (seção 4). |

Método não permitido na rota existente retorna `405 METHOD_NOT_ALLOWED` com o
cabeçalho `Allow` correspondente:

- `/api/v1/tasks`: `Allow: GET, POST`
- `/api/v1/tasks/{id}`: `Allow: GET, DELETE`
- `/api/v1/tasks/{id}/status`: `Allow: PATCH`
- `/api/v1/statistics`: `Allow: GET`

Rotas desconhecidas, inclusive versões não suportadas, retornam
`404 NOT_FOUND`.

### Exemplos

```http
POST /api/v1/tasks HTTP/1.1
Content-Type: application/json

{"title":"  Revisar contrato  ","priority":2}
```

```http
HTTP/1.1 201 Created
Content-Type: application/json; charset=utf-8
Location: /api/v1/tasks/1
Cache-Control: no-store
X-Content-Type-Options: nosniff

{"id":1,"title":"Revisar contrato","priority":2,"status":"PENDING","completedAt":null}
```

```http
PATCH /api/v1/tasks/1/status HTTP/1.1
Content-Type: application/json

{"status":"COMPLETED"}
```

```http
HTTP/1.1 200 OK
Content-Type: application/json; charset=utf-8

{"id":1,"title":"Revisar contrato","priority":2,"status":"COMPLETED","completedAt":"2026-12-22T14:37:55.598Z"}
```

## 3. Validação e erros

A validação é estrita:

- Campos desconhecidos no corpo retornam `400 VALIDATION_ERROR` com um item em
  `details` para o campo.
- Campos JSON duplicados (por exemplo, dois `title` ou dois `status`) são
  rejeitados com `400 VALIDATION_ERROR` e um item `details` para o campo
  duplicado; o serviço não escolhe silenciosamente "o primeiro" ou "o último".
- Tipos JSON devem corresponder exatamente: `title` e `status` são strings;
  `priority` é um número inteiro sem parte decimal ou expoente.
- `{id}` na rota deve ser um inteiro decimal positivo (`1`..`2147483647`), sem
  zero à esquerda; caso contrário retorna `400 VALIDATION_ERROR` com
  `details[{ "field": "id", ... }]`.
- `title` é normalizado com `trim` antes da validação e da persistência.
- Um corpo que não seja um objeto JSON válido retorna `400 INVALID_JSON` ou
  `400 VALIDATION_ERROR` com `field: "body"`.
- Framing HTTP (cabeçalhos, `Content-Length`, `Transfer-Encoding`, chunked e
  trailers) é interpretado pelo Indy/Horse antes da aplicação. Erros de
  transporte podem ser respondidos pelo próprio provider (por exemplo, `411
  Length Required` sem corpo JSON para espaço antes dos dois-pontos, ou `400`
  sem envelope JSON para `Transfer-Encoding` desconhecido); a aplicação não
  garante mais `400 BAD_REQUEST` para todas essas variações.

Formato padrão de erro:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "The request contains invalid values.",
    "details": [
      { "field": "title", "message": "Title is required." }
    ]
  }
}
```

`details` aparece apenas em erros de validação. Códigos da API (envelope JSON
padrão) possíveis:

| HTTP | `error.code` | Quando ocorre |
| --- | --- | --- |
| 400 | `INVALID_JSON` | Corpo ausente, JSON malformado ou com lixo após o JSON. |
| 400 | `VALIDATION_ERROR` | Campos/tipos/valores inválidos, campos duplicados, `{id}` inválido ou corpo JSON não-objeto. |
| 401 | `UNAUTHORIZED` | `X-API-Key` ausente ou incorreta quando `TASK_API_KEY` está configurada (verificado pelo middleware após o Indy receber o corpo e antes do roteamento/parser JSON). |
| 404 | `NOT_FOUND` | Tarefa inexistente ou rota desconhecida. |
| 405 | `METHOD_NOT_ALLOWED` | Método HTTP não permitido para a rota; inclui `Allow`. |
| 413 | `PAYLOAD_TOO_LARGE` | Corpo maior que 65.536 bytes, verificado após o Indy/Horse receber e bufferizar a requisição (inclusive chunked decodificado). |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | `Content-Type` diferente de `application/json` em `POST`/`PATCH`. |
| 500 | `INTERNAL_ERROR` | Falha inesperada; nenhum detalhe interno/stack trace é exposto. |
| 503 | `DATABASE_UNAVAILABLE` | SQL Server inacessível, timeout de comando ou operação de banco falhou. A mutação não é reportada como sucesso. |

Erros de transporte não previstos acima podem ser gerados pelo Indy sem o
envelope JSON (por exemplo `400`, `411` ou encerramento de conexão em timeout
de leitura). Não são emitidos pela aplicação os códigos `BAD_REQUEST`,
`REQUEST_TIMEOUT`, `EXPECTATION_FAILED`, `HEADERS_TOO_LARGE` ou
`SERVICE_UNAVAILABLE` do host customizado anterior.

Respostas JSON da API usam `Content-Type: application/json; charset=utf-8` e
incluem `Cache-Control: no-store`, `X-Content-Type-Options: nosniff` e
`Connection: close` (keep-alive desabilitado no provider). Erros gerados
diretamente pelo Indy podem não usar JSON nem esses cabeçalhos.

## 4. Estatísticas — `GET /api/v1/statistics` (F04)

Rota implementada com agregação real no SQL Server; os três valores são
calculados na mesma referência de tempo UTC (`SYSUTCDATETIME()` capturado uma
vez por requisição) e refletem o estado persistido atual.

Resposta acordada:

```json
{
  "totalTasks": 3,
  "averagePendingPriority": 2.5,
  "recentlyCompletedLast7Days": 1
}
```

| Campo | Tipo | Regra |
| --- | --- | --- |
| `totalTasks` | inteiro | Quantidade atual de tarefas armazenadas (qualquer status). Tarefas removidas não contam. |
| `averagePendingPriority` | número ou `null` | Média aritmética de `priority` das tarefas atualmente `PENDING`. Quando não há tarefas `PENDING`, retornar `null` (indisponível, nunca `0`). |
| `recentlyCompletedLast7Days` | inteiro | Quantidade de tarefas atualmente `COMPLETED`, não removidas, cujo `completedAt` (transição mais recente para `COMPLETED`) esteja na janela móvel de 7 dias encerrada no instante da requisição, **inclusive nos dois limites**: `completedAt >= DATEADD(day, -7, @NowUtc) AND completedAt <= @NowUtc`. Zero quando nenhuma se qualifica. |

As consultas SQL e as regras de persistência estão em
[`DATA_MODEL.md`](DATA_MODEL.md). O schema `dbo.Tasks`, `Status`, `CompletedAt`
(UTC) e o índice `IX_Tasks_Status_CompletedAt` da F01 atendem à F04 sem
alteração de schema. Falhas de banco ou timeout retornam
`503 DATABASE_UNAVAILABLE`; a rota exige `GET` (`405` com `Allow: GET` para
outros métodos) e respeita a mesma autenticação `X-API-Key` opcional. A média é
serializada como número JSON com separador decimal invariante (`.`), ou `null`
quando não há tarefas `PENDING`.
