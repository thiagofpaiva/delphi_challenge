# Configuração e segurança

A configuração é carregada exclusivamente de variáveis de ambiente. Nenhum
segredo (senha de banco ou chave de API) é armazenado em arquivos do
repositório, documentação, logs ou respostas HTTP.

## Variáveis de ambiente

| Variável | Padrão | Sensível? | Descrição |
| --- | --- | --- | --- |
| `TASK_LISTEN_HOST` | `127.0.0.1` | Não | Endereço de escuta do servidor HTTP. O padrão é loopback (apenas máquina local). Use `0.0.0.0` somente atrás de proxy/controle de rede adequado. |
| `TASK_LISTEN_PORT` | `8080` | Não | Porta HTTP (`1`–`65535`). |
| `TASK_HTTP_READ_TIMEOUT_SECONDS` | `10` | Não | Prazo global (1–120 s) para receber a requisição HTTP completa (linha, cabeçalhos, corpo e trailers chunked). Exceder retorna `408 REQUEST_TIMEOUT` e encerra a conexão. |
| `TASK_HTTP_WRITE_TIMEOUT_SECONDS` | `10` | Não | Timeout de envio (1–120 s) aplicado via `SO_SNDTIMEO` no socket aceito. Se o cliente não consumir a resposta, o envio é abortado e a conexão é fechada. |
| `TASK_HTTP_MAX_CONNECTIONS` | `64` | Não | Máximo de conexões HTTP simultâneas (1–1024). Excedente recebe `503 SERVICE_UNAVAILABLE` e é fechada após drenagem limitada do pedido (primeiro byte até 50 ms, total 100 ms, 16 KB; backlog de escuta 128) para evitar RST. |
| `TASK_DB_SERVER` | `localhost` | Não | Servidor/instância SQL Server. Com autenticação integrada do Windows, use `localhost` ou `localhost,1433`; neste ambiente `127.0.0.1` falhou no SSPI. Com login SQL, o hostname/IP explícito pode ser usado. |
| `TASK_DB_DATABASE` | `delphi_challenge` | Não | Nome do banco de dados. O ambiente já possui o banco dedicado `delphi_challenge`. |
| `TASK_DB_USER` | vazio | Não (nome de usuário) | Usuário SQL Server. Se vazio, o serviço usa **autenticação integrada do Windows** (`Trusted_Connection=Yes`). |
| `TASK_DB_PASSWORD` | vazio | **Sim** | Senha do login SQL; usada somente quando `TASK_DB_USER` não é vazio. Forneça apenas pelo ambiente. |
| `TASK_DB_ODBC_DRIVER` | `ODBC Driver 17 for SQL Server` | Não | Nome do driver ODBC instalado (32 bits para executável Win32; 64 bits para Win64). |
| `TASK_DB_ENCRYPT` | `true` | Não | Criptografia TLS da conexão ODBC com o SQL Server (`yes`/`no`, `true`/`false`, `1`/`0`, `on`/`off`). |
| `TASK_DB_TRUST_SERVER_CERTIFICATE` | `true` | Não | Aceita certificado autoassinado do SQL Server. O padrão `true` facilita o desenvolvimento local; em produção use `false` com certificado confiável. |
| `TASK_DB_LOGIN_TIMEOUT_SECONDS` | `10` | Não | Timeout de login/conexão ao SQL Server (`1`–`120` segundos). |
| `TASK_DB_COMMAND_TIMEOUT_SECONDS` | `15` | Não | Timeout de execução de comandos SQL no FireDAC/ODBC (`1`–`300` segundos; aplicado via `ResourceOptions.CmdExecTimeout`). Exceder retorna `503 DATABASE_UNAVAILABLE`. |
| `TASK_API_KEY` | vazio | **Sim** | Chave compartilhada opcional. Quando definida e não vazia, toda requisição deve enviar `X-API-Key` com esse valor. Vazio desabilita a autenticação (modo local). |

Valores booleanos inválidos, porta fora do intervalo ou nomes obrigatórios
vazios impedem a inicialização com mensagem clara. O serviço não registra
senha nem `TASK_API_KEY`; no startup apenas um resumo seguro é impresso
(mostrando se a autenticação/chave está habilitada, sem valores secretos).

## Exemplo local (PowerShell)

```powershell
$env:TASK_DB_SERVER = 'localhost'
$env:TASK_DB_DATABASE = 'delphi_challenge'
# Autenticação integrada: não defina TASK_DB_USER/TASK_DB_PASSWORD.
# Chave de API opcional (nunca versionar o valor real):
# $env:TASK_API_KEY = '<defina-no-ambiente>'
.\build\Win32\Debug\bin\TaskManager.Service.exe
```

## Autenticação SQL opcional

```powershell
$env:TASK_DB_USER = '<usuario>'
$env:TASK_DB_PASSWORD = '<senha-fornecida-pelo-ambiente>'
```

A senha nunca deve ser colocada em scripts versionados, documentação ou
argumentos de linha de comando visíveis.

## Segurança de comunicação

- **HTTP local:** por padrão o serviço escuta apenas em `127.0.0.1:8080` e
  serve HTTP. Isso é adequado para desenvolvimento/execução local com o cliente
  VCL na mesma máquina.
- **TLS em produção:** o serviço não termina TLS internamente. Para tráfego fora
  da máquina local, publique-o atrás de um proxy reverso TLS confiável
  (IIS/NGINX/equivalente) com certificado válido, ou restrinja a rede/firewall
  ao loopback/host confiável. O cliente VCL deve usar `https://` nesse cenário.
  Essa é uma limitação documentada da F01 (sem dependência de OpenSSL/DLLs
  externas no processo Delphi).
- **Chave de API:** recomendada em qualquer ambiente compartilhado. A
  comparação é feita em tempo constante; a chave não aparece em logs nem no
  corpo de erros. Envie `X-API-Key` somente sobre TLS. Respostas de erro usam
  `401 UNAUTHORIZED` sem revelar a chave esperada.
- **Conexão SQL Server:** `TASK_DB_ENCRYPT=true` por padrão. Em produção,
  configure `TASK_DB_TRUST_SERVER_CERTIFICATE=false` e utilize certificado
  confiável no SQL Server. Prefira autenticação integrada do Windows ou um login
  SQL com privilégio mínimo.
- **Privilégios SQL:** o script de schema exige permissão de DDL (por exemplo
  `db_owner`/`db_ddladmin`). Em runtime, o login do serviço precisa apenas de
  `SELECT`, `INSERT`, `UPDATE` e `DELETE` em `dbo.Tasks`.
- **Entrada e erros:** o transporte HTTP faz parsing incremental da requisição
  sem bufferizar o corpo como `TIdHTTPServer` faria. Cabeçalhos têm limites de
  linha/quantidade/total; nomes de cabeçalho são tokens estritos (espaço antes
  dos dois-pontos/obs-fold são rejeitados); trailers chunked são validados com
  a mesma regra de campo `nome: valor` e não podem redefinir framing, roteamento ou
  autenticação. Valores brutos de cabeçalhos e trailers são validados antes de
  remover OWS: CTL (`< 0x20`, exceto HTAB) e DEL (`0x7F`) em qualquer posição
  (incluindo VT/FF/CR em `Content-Length`/`Transfer-Encoding`) retornam
  `400 BAD_REQUEST`; apenas SP/HTAB são removidos das bordas. O `X-API-Key` é validado antes de qualquer leitura de corpo;
  `Content-Length` acima de 65.536 bytes é recusado imediatamente com `413`; em
  `Transfer-Encoding: chunked` cada chunk e o acumulado são verificados antes de
  alocar/ler; o recebimento inteiro tem deadline
  (`TASK_HTTP_READ_TIMEOUT_SECONDS`, padrão 10 s); `Content-Length` duplicado,
  `Transfer-Encoding` ambíguo e chunked malformado retornam `400 BAD_REQUEST`.
  O envio tem timeout de socket (`TASK_HTTP_WRITE_TIMEOUT_SECONDS`) e o número de
  conexões simultâneas é limitado (`TASK_HTTP_MAX_CONNECTIONS`, padrão 64;
  excedente recebe `503 SERVICE_UNAVAILABLE`). Antes de fechar a conexão
  excedente, o servidor drena bytes do pedido com orçamento limitado (primeiro
  byte até 50 ms, 100 ms no total, 16 KB) para evitar RST; clientes que atrasem
  além disso ou enviem corpos >16 KB ainda podem ver reset, e conexões ociosas
  consomem no máximo esse orçamento no thread ouvinte. Cada contexto processa no
  máximo uma requisição: o `InputBuffer` é limpo e a conexão é fechada ao final
  (sem reexecução do `OnExecute`). O JSON passa por varredura
  iterativa de profundidade máxima 32 antes do parser recursivo, evitando stack
  overflow por aninhamento; strings/escapes são respeitados. Caminhos não são
  decodificados para roteamento (`%3F` não vira query). Conexões são de uma
  requisição (`Connection: close`). Todos os valores SQL são vinculados como
  parâmetros; campos JSON duplicados/desconhecidos e tipos incorretos são
  rejeitados; exceções internas/stack traces não são devolvidos ao cliente;
  erros de banco e timeouts de comando retornam `503 DATABASE_UNAVAILABLE` com
  mensagem genérica e nunca mascaram uma mutação falha como sucesso.
- **Logs:** o serviço registra apenas nível, timestamp, resumo sem segredos e
  mensagens de erro do servidor; não registra corpo de requisição nem cabeçalho
  `X-API-Key`.

## Checklist de produção

1. `TASK_LISTEN_HOST` restrito/loopback atrás de proxy TLS.
2. `TASK_API_KEY` definida com valor forte fora do repositório.
3. `TASK_DB_ENCRYPT=true` e `TASK_DB_TRUST_SERVER_CERTIFICATE=false`.
4. Autenticação integrada ou login SQL dedicado com permissão apenas em
   `dbo.Tasks`.
5. Banco/serviço SQL Server com backup e monitoramento operacional.
6. Nunca versionar `.env`, senhas, chaves ou logs com dados sensíveis.
