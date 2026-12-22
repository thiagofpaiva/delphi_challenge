# Modelo de dados e SQL Server

Os scripts SQL da F01 ficam em `sql/` e não contêm segredos nem credenciais.

## Scripts

| Script | Finalidade | Como executar |
| --- | --- | --- |
| `sql/000_create_database.sql` | Cria o banco `delphi_challenge` se ainda não existir. Idempotente. Requer permissão de criação de banco (`dbcreator` ou administrador local). | `sqlcmd -S localhost -E -i sql\000_create_database.sql` |
| `sql/001_create_tasks_schema.sql` | Cria `dbo.Tasks`, constraints e índice no banco selecionado. Idempotente. | `sqlcmd -S localhost -E -d delphi_challenge -i sql\001_create_tasks_schema.sql` |

O banco dedicado `delphi_challenge` já pode existir no ambiente; nesse caso
basta executar o script `001` apontando `-d delphi_challenge`. Para outro nome
de banco, ajuste `TASK_DB_DATABASE` e execute o script `001` no banco desejado.

## Tabela `dbo.Tasks`

```sql
CREATE TABLE dbo.Tasks
(
    Id          INT IDENTITY(1, 1) NOT NULL,
    Title       NVARCHAR(200) NOT NULL,
    Priority    INT NOT NULL,
    Status      VARCHAR(16) NOT NULL,
    CompletedAt DATETIME2(7) NULL,
    CONSTRAINT PK_Tasks PRIMARY KEY CLUSTERED (Id ASC),
    CONSTRAINT CK_Tasks_Title_NotBlank
        CHECK (LEN(LTRIM(RTRIM(Title))) > 0),
    CONSTRAINT CK_Tasks_Priority_Range
        CHECK (Priority >= 0),
    CONSTRAINT CK_Tasks_Status
        CHECK (Status IN ('PENDING', 'COMPLETED')),
    CONSTRAINT CK_Tasks_CompletedAt_Consistency
        CHECK (
            (Status = 'COMPLETED' AND CompletedAt IS NOT NULL)
            OR
            (Status = 'PENDING' AND CompletedAt IS NULL)
        )
);
```

| Coluna | Tipo | Nulidade | Regra |
| --- | --- | --- | --- |
| `Id` | `INT IDENTITY(1,1)` | Não | Chave primária; identidade estável usada pelo cliente VCL. |
| `Title` | `NVARCHAR(200)` | Não | Texto Unicode; não vazio/apenas espaços; máximo 200 caracteres. O serviço faz `trim` antes de gravar. |
| `Priority` | `INT` | Não | Inteiro de 32 bits, mínimo `0` (`0`..`2147483647`). |
| `Status` | `VARCHAR(16)` | Não | Apenas `PENDING` ou `COMPLETED`. |
| `CompletedAt` | `DATETIME2(7)` | Sim | UTC; obrigatório quando `COMPLETED`, `NULL` quando `PENDING`. |

Índice de apoio às consultas de tarefas/estatísticas:

```sql
CREATE NONCLUSTERED INDEX IX_Tasks_Status_CompletedAt
    ON dbo.Tasks (Status, CompletedAt)
    INCLUDE (Priority);
```

## Regras de integridade

- `CK_Tasks_Title_NotBlank` impede títulos vazios mesmo em escrita direta.
  O limite de 200 caracteres é garantido por `NVARCHAR(200)` e também validado
  na aplicação (incluindo rejeição de caracteres de controle).
- `CK_Tasks_Priority_Range` impede prioridade negativa.
- `CK_Tasks_Status` restringe os estados válidos.
- `CK_Tasks_CompletedAt_Consistency` garante que `Status` e `CompletedAt` nunca
  fiquem inconsistentes.
- `DELETE` é físico: tarefas removidas não existem mais e ficam fora de todas
  as contagens/estatísticas.

## Transição de status no SQL Server

O repositório (`TaskManager.Infrastructure.SQLServerTaskRepository`) executa
uma única instrução `UPDATE ... OUTPUT ...` com parâmetros vinculados
(`:NewStatus`, `:CheckStatus`, `:Id`):

```sql
UPDATE dbo.Tasks
SET Status = :NewStatus,
    CompletedAt = CASE
        WHEN :CheckStatus = 'COMPLETED' AND Status = 'PENDING' THEN SYSUTCDATETIME()
        WHEN :CheckStatus = 'PENDING' THEN NULL
        ELSE CompletedAt
    END
OUTPUT INSERTED.Id, INSERTED.Title, INSERTED.Priority,
       INSERTED.Status, INSERTED.CompletedAt
WHERE Id = :Id;
```

- `SYSUTCDATETIME()` é a fonte do timestamp UTC (precisão de 100 ns no banco).
- `COMPLETED -> COMPLETED` preserva `CompletedAt`.
- A operação é atômica: se o `UPDATE` não retorna linha, a tarefa não existe e
  a API responde `404`; falhas de banco viram `503 DATABASE_UNAVAILABLE` e nunca
  são reportadas como sucesso.
- Todas as instruções utilizam parâmetros; não há concatenação de entrada do
  usuário em SQL.
- Cada conexão FireDAC/ODBC é configurada com `CmdExecTimeout` derivado de
  `TASK_DB_COMMAND_TIMEOUT_SECONDS` (padrão 15 s), além de
  `TASK_DB_LOGIN_TIMEOUT_SECONDS` (padrão 10 s). Timeout de login ou comando é
  convertido em `ETaskStorageException` e respondido como
  `503 DATABASE_UNAVAILABLE`, sem reportar sucesso.

## Consulta de estatísticas (F04 — implementada)

O endpoint `GET /api/v1/statistics` executa uma consulta real no SQL Server
usando a mesma fonte de tempo UTC capturada uma vez por requisição:

```sql
DECLARE @NowUtc DATETIME2(7) = SYSUTCDATETIME();

SELECT
    COUNT_BIG(*) AS TotalTasks,
    AVG(CASE
            WHEN Status = 'PENDING' THEN CAST(Priority AS DECIMAL(19, 4))
        END) AS AveragePendingPriority,
    COUNT_BIG(CASE
            WHEN Status = 'COMPLETED'
             AND CompletedAt >= DATEADD(day, -7, @NowUtc)
             AND CompletedAt <= @NowUtc
            THEN 1
        END) AS RecentlyCompletedLast7Days
FROM dbo.Tasks;
```

O repositório expõe ainda `GetStatisticsAtUtc(@NowUtc)` para testes
determinísticos de fronteira; a produção usa `GetStatistics`, que captura
`SYSUTCDATETIME()` no próprio SQL Server. Semântica na API (contrato em
`docs/API_CONTRACT.md`):

- `TotalTasks`: `COUNT_BIG(*)` de todas as tarefas atuais.
- `AveragePendingPriority`: `NULL` no SQL quando não há tarefas `PENDING`;
  serializado como `null` (indisponível), nunca `0`. Quando há tarefas
  pendentes, é a média aritmética das prioridades atuais, sem overflow por usar
  `DECIMAL(19,4)`.
- `RecentlyCompletedLast7Days`: `COUNT_BIG(...)` retorna `0` quando nenhuma
  tarefa se qualifica; inclui apenas tarefas atualmente `COMPLETED` (não
  removidas) com `CompletedAt` na janela inclusiva
  `[@NowUtc - 7 dias, @NowUtc]`.
- Devolver a tarefa para `PENDING` limpa `CompletedAt`; completá-la novamente
  grava um novo `CompletedAt`, refletindo automaticamente nas consultas.
- Falhas de banco/timeout viram `ETaskStorageException` e respondem
  `503 DATABASE_UNAVAILABLE`.

O endpoint está implementado em `TaskManager.Api.Controller`/`Json` e
`TTaskService.GetStatistics`/`TSQLServerTaskRepository.GetStatistics`.
