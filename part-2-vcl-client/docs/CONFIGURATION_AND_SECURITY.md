# Configuração e segurança do cliente VCL (F02/F03/F04)

O cliente VCL (`TaskManager.Client.exe`) acessa o serviço exclusivamente pela
API versionada documentada em
[`part-1-delphi-service-sql/docs/API_CONTRACT.md`](../../part-1-delphi-service-sql/docs/API_CONTRACT.md),
para listagem/criação (F02), alteração de status/exclusão (F03) e estatísticas
(F04). As operações da F03/F04 usam a mesma URL base, os mesmos timeouts e a
mesma chave `X-API-Key` opcional; nenhuma variável de ambiente adicional de
segredo é necessária. Nenhuma configuração sensível é gravada em arquivos do
repositório.

## 1. Variáveis de ambiente do cliente

| Variável | Padrão | Sensível? | Descrição |
| --- | --- | --- | --- |
| `TASK_CLIENT_BASE_URL` | `http://127.0.0.1:8080/api/v1` | Não | URL base completa da API `/api/v1`. Barras finais são removidas. É obrigatório terminar em `/api/v1` (inclusive atrás de proxy, ex.: `https://host/taskmanager/api/v1`). Não pode conter usuário/senha, query string ou fragmento. |
| `TASK_CLIENT_API_KEY` | vazio | **Sim** | Chave compartilhada opcional enviada no cabeçalho `X-API-Key` em todas as requisições. Quando vazia, o cliente não envia o cabeçalho (modo local sem autenticação). Deve ser igual à `TASK_API_KEY` configurada no serviço, quando habilitada. |
| `TASK_CLIENT_CONNECT_TIMEOUT_MS` | `5000` | Não | Timeout de conexão em milissegundos (`100`–`120000`). |
| `TASK_CLIENT_RESPONSE_TIMEOUT_MS` | `10000` | Não | Timeout de resposta em milissegundos (`100`–`120000`). |

Valores inválidos impedem a inicialização: o cliente exibe uma caixa de diálogo
explicando o problema (sem ecoar o valor da chave) e encerra com código `1`.

### Política de transporte

- **HTTP local:** `http://` é aceito somente para hosts de loopback
  (`localhost`, `127.0.0.0/8` e `::1`). Esse é o modo padrão para executar o
  serviço e o cliente na mesma máquina (`http://127.0.0.1:8080/api/v1`).
- **HTTPS remoto:** qualquer host fora de loopback exige `https://`. A
  validação TLS é delegada ao `TNetHTTPClient`/`THTTPClient` do Delphi
  (`System.Net.HttpClient`/WinHTTP/Schannel), que usa a cadeia de certificados
  do repositório do Windows (Schannel). O cliente não instala callback para
  aceitar certificados inválidos nem desabilita a validação, não usa cookies e
  não segue redirecionamentos HTTP (evitando encaminhar `X-API-Key` para outro
  host).
- **Biblioteca e motor:** todas as chamadas usam `TRequest`/`IResponse` do
  **RESTRequest4Delphi v4.0.34** vendorizado em
  `part-2-vcl-client/vendor/restrequest4delphi` (MIT, sem Boss/internet no
  build). O define do projeto é `RR4D_NETHTTP`, escolhido por usar
  `TNetHTTPClient`/`THTTPClient` (WinHTTP/Schannel, sem OpenSSL) e permitir
  timeouts separados (`ConnectionTimeout`/`ResponseTimeout`), cabeçalhos
  customizados e desativação de redirect/cookies. O upstream `v4.0.34` compila
  em Delphi 10.1 Berlin com o motor padrão, mas seu adaptador NetHTTP usa APIs
  mais novas de `TNetHTTPClient` e aceitava qualquer certificado/seguia
  redirect por padrão; os patches locais mínimos de compatibilidade Berlin e
  segurança aplicados ao vendor estão detalhados em
  `vendor/restrequest4delphi/VERSION.md`. O motor padrão REST.Client foi
  descartado porque no Berlin o `IRequest` do RR4D não expõe timeouts
  separados nem desativação de redirect. Os timeouts são mapeados para
  `ResponseTimeout`/`ConnectionTimeout` do `TNetHTTPClient`; o corte temporal
  efetivo depende do WinHTTP/Schannel do Windows.
- **Chave de API:** recomendada apenas sobre HTTPS em ambientes
  compartilhados. Caracteres de controle (CR/LF etc.) são recusados na
  configuração para impedir injeção de cabeçalho. A chave não é exibida na
  interface, não é gravada em disco, não é registrada em logs e não aparece em
  mensagens de erro. O cabeçalho na tela mostra apenas a URL base e se há chave
  configurada (sem o valor).
- **TLS no serviço:** conforme
  [`part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md`](../../part-1-delphi-service-sql/docs/SECURITY_AND_CONFIGURATION.md),
  o serviço não termina TLS internamente; em tráfego fora da máquina local ele
  deve ficar atrás de um proxy reverso TLS confiável, e o cliente deve apontar
  `TASK_CLIENT_BASE_URL` para esse endereço `https://`.
- **Dados locais:** o cliente não persiste tarefas localmente (nem arquivo,
  nem banco, nem cache em disco). A lista exibida é apenas o resultado da
  última consulta ao serviço; falhas de atualização não substituem a resposta
  do serviço por dados locais.
- **Logs:** o cliente não grava arquivo de log nem imprime cabeçalhos ou chave
  de API. Erros exibidos vêm de mensagens controladas pelo adaptador HTTP
  (transporte/TLS/status da API) ou de detalhes de validação retornados pelo
  serviço.

## 2. Como executar localmente (PowerShell)

1. Suba o serviço da Parte 1 apontando para o banco configurado e, se usar
   autenticação, defina `TASK_API_KEY` no ambiente do serviço:

```powershell
$env:TASK_DB_SERVER = 'localhost'
$env:TASK_DB_DATABASE = 'delphi_challenge_test'
# Opcional (mesmo valor deve ser usado no cliente):
# $env:TASK_API_KEY = '<valor-fornecido-pelo-ambiente>'
.\part-1-delphi-service-sql\build\Win32\Debug\bin\TaskManager.Service.exe
```

2. No ambiente do cliente, aponte a URL base e, se aplicável, a mesma chave:

```powershell
$env:TASK_CLIENT_BASE_URL = 'http://127.0.0.1:8080/api/v1'
# Opcional; nunca versionar o valor real:
# $env:TASK_CLIENT_API_KEY = '<mesmo-valor-de-TASK_API_KEY>'
# $env:TASK_CLIENT_CONNECT_TIMEOUT_MS = '5000'
# $env:TASK_CLIENT_RESPONSE_TIMEOUT_MS = '10000'
.\part-2-vcl-client\build\Win32\Debug\bin\TaskManager.Client.exe
```

Para acesso remoto, use um proxy TLS confiável e:

```powershell
$env:TASK_CLIENT_BASE_URL = 'https://tarefas.exemplo.local/api/v1'
$env:TASK_CLIENT_API_KEY = '<chave-fornecida-pelo-ambiente>'
```

## 3. Segurança no código

- `TaskManager.Client.Config` valida URL, esquema, loopback/TLS, timeouts e
  caracteres de controle da chave; `TClientSettings.DescribeSafe` nunca inclui
  o valor da chave (coberto por teste unitário e pelo E2E, que gera uma chave
  efêmera em memória e verifica que ela não aparece na saída do serviço).
- `TaskManager.Client.ApiFactory` é o composition boundary do cliente:
  `TTaskApiFactory.CreateTaskApiFromSettings` valida URL base não vazia,
  timeouts positivos e rejeita transporte nulo ou produto nulo retornado pelos
  hooks `NewTransport`/`NewTaskApi` (com `EClientConfigurationException` e
  mensagem de composição específica para o transporte ou a API ausente);
  o `TaskManager.Client.dpr` carrega `TASK_CLIENT_*` por
  `LoadClientSettingsFromEnvironment` (que mantém a validação completa de
  URL/TLS/chave) e obtém `ITaskApi` pela fábrica, sem instanciar diretamente
  `THttpTransport`/`TTaskApiClient`.
- `TaskManager.Client.HttpTransport` cria um `TRequest` (`RESTRequest4Delphi`,
  motor `RR4D_NETHTTP`) por chamada, configura `Timeout` de resposta e
  `ConnectionTimeout` de conexão, envia `Accept: application/json`,
  `Content-Type: application/json; charset=utf-8` somente em corpos,
  `X-API-Key` somente quando a chave está configurada e mapeia erros
  (`ENetHTTPClientException`/`ENetException`) para mensagens seguras sem expor a
  chave. O adaptador NetHTTP vendorizado mantém `HandleRedirects=False`,
  `AllowCookies=False` e a validação TLS nativa; não usa `OnValidateServerCertificate`
  para aceitar certificados inválidos.
- `TaskManager.Client.TaskApiClient` valida o formato das respostas JSON,
  confere se `PATCH /tasks/{id}/status` retornou o mesmo id/status solicitados,
  converte erros documentados (`VALIDATION_ERROR`, `UNAUTHORIZED`,
  `DATABASE_UNAVAILABLE`, `SERVICE_UNAVAILABLE`, `NOT_FOUND`,
  `INTERNAL_ERROR`, etc.) em exceções tipadas com mensagens seguras e não
  inclui cabeçalhos da requisição nessas mensagens.
- Nenhum arquivo do repositório contém senha, chave de API ou `.env`.
