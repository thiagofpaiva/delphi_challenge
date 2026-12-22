# Contrato da API — F01 (`/api/v1`)

Versão inicial da API do serviço de tarefas. Todas as rotas de tarefas ficam sob
`/api/v1`. Versões futuras da API devem usar prefixos próprios (por exemplo,
`/api/v2`), sem alterar o contrato abaixo.

- URL local padrão: `http://127.0.0.1:8080/api/v1`
- Formato: JSON codificado em UTF-8.
- Requisições `POST` e `PATCH` devem enviar `Content-Type: application/json`
  (parâmetros como `; charset=utf-8` são aceitos).
- Tamanho máximo do corpo: **65.536 bytes**, imposto **durante a recepção**
  antes de qualquer alocação ilimitada: `Content-Length` acima do limite é
  recusado com `413` sem ler o corpo; no modo `Transfer-Encoding: chunked`,
  cada chunk e o total acumulado são verificados antes de alocar/ler o chunk.
- Limites de transporte: linha de requisição e cada cabeçalho até 8.192 bytes,
  no máximo 100 cabeçalhos e 32.768 bytes de cabeçalhos; trailers chunked até
  32 linhas / 8.192 bytes. O recebimento completo da requisição (linha, cabeçalhos
  e corpo) tem prazo global configurável por
  `TASK_HTTP_READ_TIMEOUT_SECONDS` (padrão 10 s). Exceder o prazo retorna
  `408 REQUEST_TIMEOUT`. O envio de respostas usa timeout de socket configurável
  por `TASK_HTTP_WRITE_TIMEOUT_SECONDS` (padrão 10 s) e há limite de conexões
  simultâneas `TASK_HTTP_MAX_CONNECTIONS` (padrão 64). Conexões acima do limite
  recebem `503 SERVICE_UNAVAILABLE`.
- Nomes de cabeçalho são tokens RFC 7230: espaços/tab **antes dos dois-pontos**
  (`Content-Length : 10`) e campos dobráveis obsoletos são recusados com
  `400 BAD_REQUEST`. O valor bruto do cabeçalho é validado antes de qualquer
  normalização: caracteres CTL (`< 0x20`, exceto HTAB) e DEL (`0x7F`) em
  qualquer posição — incluindo VT/FF/CR nas bordas de `Content-Length` ou
  `Transfer-Encoding` — retornam `400 BAD_REQUEST`; somente OWS SP/HTAB é
  removido das bordas após a validação. Trailer chunked deve ser um campo válido
  `nome: valor`, com a mesma validação bruta de CTL; trailer sem dois-pontos,
  malformado ou que tente redefinir campos de framing, roteamento ou autenticação
  (`Content-Length`, `Transfer-Encoding`, `Host`, `Connection`, `Expect`,
  `X-API-Key`, `Trailer`) retorna `400 BAD_REQUEST` e a requisição não é
  processada.
- Limite de aninhamento JSON: **32 níveis**, verificado por varredura iterativa
  antes do parser `System.JSON`, respeitando strings e escapes (`\"`, `\\`).
  Exceder o limite retorna `400 VALIDATION_ERROR` com `details[{ "field":
  "body", ... }]`; o processo não é encerrado por stack overflow.
- Caminhos são roteados sem decodificar `%XX`: `%3F` não vira separador de
  query (`/api/v1/tasks%3F...` não casa com `/api/v1/tasks`). Apenas um `?`
  literal separa a query string antes do roteamento.
- Autenticação opcional: quando `TASK_API_KEY` está configurada no serviço,
  todas as requisições devem enviar o cabeçalho `X-API-Key: <valor>`. A
  autenticação é verificada **antes de ler o corpo** (uma requisição sem chave
  recebe `401` mesmo com `Content-Length` grande). Quando a variável não está
  definida, a autenticação fica desabilitada para desenvolvimento local.
- Conexões: uma requisição por conexão; o serviço responde com
  `Connection: close` e encerra a conexão após a resposta.
- `Expect: 100-continue` é suportado para requisições aceitas; `Expect`
  desconhecido retorna `417 EXPECTATION_FAILED`.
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
- `Content-Length` inválido/duplicado, `Transfer-Encoding` desconhecido ou
  combinado com `Content-Length`, chunked malformado ou cabeçalhos malformados
  retornam `400 BAD_REQUEST`.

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

`details` aparece apenas em erros de validação. Códigos possíveis:

| HTTP | `error.code` | Quando ocorre |
| --- | --- | --- |
| 400 | `BAD_REQUEST` | Framing HTTP inválido: `Content-Length` inválido/duplicado/com CTL, `Transfer-Encoding` inválido/combinado/com CTL, chunked/trailer malformado, trailer proibido, cabeçalho malformado, valor de cabeçalho/trailer com CTL (VT/FF/CR etc.) ou com espaço antes dos dois-pontos. |
| 400 | `INVALID_JSON` | Corpo ausente, JSON malformado ou com lixo após o JSON. |
| 400 | `VALIDATION_ERROR` | Campos/tipos/valores inválidos, campos duplicados, `{id}` inválido ou corpo JSON não-objeto. |
| 401 | `UNAUTHORIZED` | `X-API-Key` ausente ou incorreta quando `TASK_API_KEY` está configurada (verificado antes de ler o corpo). |
| 404 | `NOT_FOUND` | Tarefa inexistente ou rota desconhecida. |
| 405 | `METHOD_NOT_ALLOWED` | Método HTTP não permitido para a rota; inclui `Allow`. |
| 408 | `REQUEST_TIMEOUT` | Requisição não recebida por completo dentro de `TASK_HTTP_READ_TIMEOUT_SECONDS`. |
| 413 | `PAYLOAD_TOO_LARGE` | Corpo maior que 65.536 bytes (rejeitado antes de alocar/ler o excesso, inclusive em chunked). |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | `Content-Type` diferente de `application/json` em `POST`/`PATCH`. |
| 417 | `EXPECTATION_FAILED` | Cabeçalho `Expect` diferente de `100-continue`. |
| 431 | `HEADERS_TOO_LARGE` | Linha/cabeçalho grande demais, cabeçalhos em excesso ou trailers chunked acima do limite. |
| 500 | `INTERNAL_ERROR` | Falha inesperada; nenhum detalhe interno/stack trace é exposto. |
| 503 | `DATABASE_UNAVAILABLE` | SQL Server inacessível, timeout de comando ou operação de banco falhou. A mutação não é reportada como sucesso. |
| 503 | `SERVICE_UNAVAILABLE` | Limite de conexões HTTP simultâneas (`TASK_HTTP_MAX_CONNECTIONS`) atingido; a conexão excedente recebe o JSON 503 e é fechada após drenagem limitada (até 50 ms pelo primeiro byte, 100 ms no total e 16 KB) para evitar RST. |

Todos os erros usam `Content-Type: application/json; charset=utf-8`. Respostas
JSON incluem `Cache-Control: no-store`, `X-Content-Type-Options: nosniff` e
`Connection: close`.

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
