# RESTRequest4Delphi vendorizado

- Upstream: https://github.com/viniciussanchez/RESTRequest4Delphi
- Tag: `v4.0.34`
- Commit: `0faf66ede9a60da0b4feedf84dc8a8c9076c2551`
- Licença: MIT (`LICENSE` neste diretório, Copyright (c) 2018 HashLoad)
- Data do commit upstream: 2026-09-26
- Arquivos vendorizados: somente os fontes necessários ao motor
  `RR4D_NETHTTP` em `src/` (`RESTRequest4D.pas`,
  `RESTRequest4D.Request.Contract.pas`,
  `RESTRequest4D.Request.Adapter.Contract.pas`,
  `RESTRequest4D.Response.Contract.pas`,
  `RESTRequest4D.Request.NetHTTP.pas`,
  `RESTRequest4D.Response.NetHTTP.pas`, `RESTRequest4D.Utils.pas`).

## Motor e define

O cliente compila com o define `RR4D_NETHTTP` nos `.dproj` do cliente e dos
testes. O motor usa `TNetHTTPClient`/`THTTPClient` do Delphi
(`System.Net.HttpClient`/WinHTTP/Schannel no Windows), sem OpenSSL, com
timeouts de conexão e resposta separados, cabeçalhos customizados e validação
nativa de certificado.

## Compatibilidade com Delphi 10.1 Berlin (compiler 31.0)

O upstream `v4.0.34` compila em Berlin com o motor padrão (Delphi REST.Client),
mas o arquivo `RESTRequest4D.Request.NetHTTP.pas` do upstream usa APIs de
`TNetHTTPClient` ausentes em Berlin (`CustHeaders`, `SynchronizeEvents`,
`OnSendData`, sobrecargas mais novas de `Post`/`Put`/multipart). Os tags
`v4.0.33` até `v4.0.8` também não compilam com `RR4D_NETHTTP` em Berlin pelos
mesmos motivos; `v4.0.7` compila, porém não implementa cabeçalhos no Berlin,
segue redirecionamentos por padrão e não expõe timeouts separados. Por isso o
`v4.0.34` foi mantido com os patches locais abaixo no adaptador NetHTTP
vendorizado.

## Patches locais em `RESTRequest4D.Request.NetHTTP.pas` / `Response.NetHTTP.pas`

1. Compatibilidade Berlin em `AddHeader`: usa `ContentType`, `Accept` e
   `CustomHeaders` do `TNetHTTPClient` de Berlin quando `COMPILERVERSION < 34`.
2. Compatibilidade Berlin em `AddText`, `ContentType`, `SynchronizedEvents` e
   no corpo `PUT` com formulário `x-www-form-urlencoded`; `SynchronizedEvents`
   é no-op no Berlin.
3. Segurança do transporte: `HandleRedirects := False`,
   `AllowCookies := False`; removido o callback
   `NetHTTPClientValidateServerCertificate` que aceitava qualquer certificado,
   mantendo a validação nativa do WinHTTP/Schannel.
4. Tratamento síncrono de erros e respostas: removidos os hooks de evento
   `OnRequestError`, `OnRequestCompleted`, `OnReceiveData`/`OnSendData` do
   adaptador (no Berlin o `TNetHTTPClient` engolia erros e sincronizava eventos
   na thread principal); erros propagam como `ENetHTTPClientException` e a
   resposta é devolvida sincronamente pelo `IResponse`.
5. Cabeçalhos e UTF-8: não envia `Content-Type` padrão em GET/DELETE sem corpo;
   remove `Accept-Encoding: utf-8` (content-coding inválido) e envia o
   `User-Agent` sem o prefixo duplicado `User-Agent:`; `TResponseNetHTTP.Content`
   decodifica a resposta como UTF-8.

Nenhuma outra alteração foi feita no código upstream; os testes de transporte
em `tests/TaskManager.Client.Tests.Transport.pas` cobrem cabeçalhos
(`Accept`, `X-API-Key`, `Accept-Encoding` ausente, `User-Agent`),
`Set-Cookie` sem armazenamento/reenvio, corpo UTF-8, status/204,
redirecionamento não seguido, erro de rede seguro e método não suportado.
