# Product requirements: Delphi task manager

## 1. Summary and problem

Deliver a two-part Delphi task manager for an operator to create, review, complete and remove tasks and view current task statistics. The service persists tasks in SQL Server; a Windows VCL client provides the user interface and accesses task data exclusively through that service. The product addresses the need for a simple shared source of task information and an overview of workload and recent completions.

**Source:** [teste_delphi.pdf](teste_delphi.pdf), pages 1–2, plus the project layout, project group and API versioning requirements supplied by the requester. The source describes a three-day technical exercise, not an established production SLA.

## 2. Actors, objectives and measures

- **Task operator:** maintains tasks and reviews statistics in the VCL application.
- **API consumer:** accesses the service's versioned task and statistics capabilities; the VCL client is the required consumer.
- **Developer/evaluator:** opens both Delphi projects together, runs the solution, and reviews its behavior and data structure documentation.

Success means all required task operations and statistics work end to end against SQL Server, survive service/client restarts, and are accessible through the client. Completion is measured against the acceptance criteria below; performance and usability targets are **TBD**. The exercise specifies a three-day delivery window and requires a GitHub repository for evaluation.

## 3. Required surfaces

- **Task list:** application entry surface, presenting all tasks and actions to add, change status, delete and view statistics.
- **Task entry:** captures the information required to add a task and returns to the list.
- **Statistics view:** presents the three required aggregate values and returns to the task list. It may be part of the list surface.
- **Versioned service interface:** provides the same task and statistics capabilities to the VCL client and other API consumers.
- **Developer handoff:** project group and documentation necessary to open both projects and understand the task data structure.

No public website, account, sign-in, administration, billing or onboarding surface is required by this release. No visual reference was supplied; an intuitive VCL interface is required without a prescribed mockup.

## 4. Features and user stories

### F01 — Versioned task service and durable data

As an API consumer, I can list, add, update the status of and remove tasks so that task information is maintained centrally. The service stores task information in SQL Server, exposes its initial API under `/api/v1`, and accounts for secure communication with consumers. API behavior must report failures so clients can recover; a failed request must not be presented as a successful change. Future API versions use their own versioned prefixes. Document the task data structure and service configuration without publishing secrets. This feature supports J01–J03.

### F02 — View and add tasks

As an operator, I can see all tasks and add one with a title and numeric priority. A new task starts pending. The list shows enough information to identify each task and understand its priority and status; it also communicates an empty list or an unavailable service. Entry is the task list; adding opens task entry. The entered values must reach the service, and success returns to a refreshed list. Invalid input or a service failure leaves an understandable error and allows correction or retry without claiming success. Related journeys: J01 and J03.

### F03 — Change status and remove tasks

As an operator, I can change the selected task between pending and completed, or remove it. Entry is a task in the list; the selected task's identity and requested action must be preserved. A successful action returns to the updated list. If the task is missing, the service is unavailable, or the action fails, explain the outcome and allow a refresh or retry. Related journeys: J02–J03.

### F04 — View task statistics

As an operator, I can see the total number of tasks, the average priority of pending tasks, and the number of tasks completed in the last seven days. Entry is the task list; the outgoing action returns there, retaining the ability to continue managing tasks. Statistics come from the service's SQL Server queries and reflect current persisted task state when requested. If unavailable, show an error and allow retry or return. Related journeys: J02–J03.

### F05 — Shared development and evaluation handoff

As a developer or evaluator, I can open a `.groupproj` containing both Delphi projects in the IDE, find the respective project contents in the designated directories, and understand the task data structure and setup. This is release-support functionality, not a separate operator journey. Related journey: J04.

## 5. Business rules and product constraints

- A task has an identity, a nonempty title, numeric priority and a status of pending or completed. Priority range and representation are **TBD**; no arbitrary scale is required by the source. Other input constraints must be documented and communicated to the user.
- A task enters the completed state when marked completed. Count it as recently completed if its most recent transition to completed falls within the rolling seven-day period ending at the statistics request time, inclusive at both boundaries. Returning it to pending removes it from the completed count; completing it again establishes a new completion time.
- Total tasks means currently stored tasks of either status. Average priority considers currently pending tasks only; when there are none, report the average as unavailable, not zero. Recently completed counts currently completed, nondeleted tasks. Deleted tasks are excluded from all statistics.
- Task operations and statistics must use persisted service data. The VCL client must not persist task data locally and must interact exclusively with the service for these operations.
- Secure communication must be considered and its configuration and expected behavior documented. The source does not require JWT or prescribe a security mechanism.
- Part 1 must be developed entirely in `part-1-delphi-service-sql`; part 2 entirely in `part-2-vcl-client`. A shared `.groupproj` must group both projects so they can be opened simultaneously in the Delphi IDE. Shared repository-level handoff material and the project group may reside outside the two project directories.
- Delphi is required for both parts; SQL Server is required for the statistics challenge. Horse is preferred, not mandatory. Factory patterns are an evaluation differentiator, not a product requirement. The brief suggests Delphi REST libraries but does not mandate one.
- Delivery must be in a GitHub repository for evaluation. Code quality, error handling, useful comments and programming practices are evaluation considerations.

## 6. Out of scope

Task editing beyond status, due dates, assignments, search, filtering, sorting, bulk actions, user accounts, offline task storage, notifications, and additional analytics are not required. A later API version is not required in this release. Deployment to GitHub is a delivery condition, not authorization to publish or create a repository.

## 7. Feature dependencies

| Feature | Depends on |
| --- | --- |
| F01 | — |
| F02 | F01 |
| F03 | F01, F02 |
| F04 | F01, F02, F03 |
| F05 | F01, F02, F03, F04 |

## 8. Product journeys and handoffs

- **J01 — Add a task:** Operator opens the task list → task entry → enters title and priority → saves → refreshed list shows the new pending task. Invalid input or a service failure permits correction or retry.
- **J02 — Maintain and review:** Operator selects an existing task → changes status or removes it → list reflects the result → opens statistics → sees the effects on aggregates → returns to the list. A missing task or unavailable service gives a recoverable error and refresh/retry path.
- **J03 — Resume and recover:** Operator opens or refreshes the application after a restart or an outage → service returns persisted tasks and statistics → operator continues work. If unavailable, the application explains the failure and allows retry; it does not substitute local task data.
- **J04 — Evaluate:** Developer opens the shared project group → both projects are available in the IDE → uses documentation to configure, run and inspect the solution. Missing prerequisites are identified in the documentation.

| Origin | Action | Destination | Preserved context | Result or recovery |
| --- | --- | --- | --- | --- |
| Application start | Open or refresh | Task list (F02) | Current service connection | All tasks or an empty/error state; retry available |
| Task list | Add | Task entry (F02) | Entered title and priority | Save returns to updated list; validation or failure permits correction/retry; cancel returns to list |
| Task list | Change status or remove selected task | Service and updated list (F01, F03) | Selected identity and requested action | Correct task changes; missing task or failure permits refresh/retry |
| Task list | View statistics | Statistics view (F04) | Current persisted task state at request | Three values or recoverable error; return to task list |
| Statistics view | Return | Task list (F02) | Latest retrievable task state | List is available for continued work; refresh/retry on failure |
| Project group | Open in IDE | Both Delphi projects (F05) | Correct project references | Both are available together; documented prerequisites support recovery |

## 9. Integration and environment contract

| Integration | Used by | Required environment and E2E mode | Configuration | Mock allowed as completion evidence? |
| --- | --- | --- | --- | --- |
| SQL Server | F01, F04 | Reachable SQL Server test instance with persistent task data; real SQL queries for end-to-end statistics | Connection and credential configuration names **TBD**, to be documented by implementation without secret values | No; mocks may cover isolated and failure behavior only |
| Delphi task service | F02–F04 | Running Part 1 service configured to use the test SQL Server; real client-to-service calls | Service address and secure communication configuration names **TBD**, to be documented | No for end-to-end client/service behavior; mocks may cover isolated and failure behavior |

Before end-to-end verification, check that configuration names and prerequisites are documented and credentials are available through the approved environment. If the real SQL Server or service is unavailable, mark dependent acceptance criteria **BLOCKED**, not passed on mock evidence. No external provider or production-only integration is required by the brief.

## 10. Acceptance criteria

- **AC-F01-001:** Given a configured service and SQL Server, when a consumer creates a task, lists tasks, changes its status and removes it using the initial API version, then each operation affects the intended persisted task and reports its result.
- **AC-F01-002:** Given persisted tasks, when the service restarts and a consumer requests the list, then the persisted tasks and their current states are returned.
- **AC-F01-003:** Given the initial service interface, when its task or statistics capabilities are called, then they are available under `/api/v1`; communication security and required configuration are documented without secret values.
- **AC-F01-004:** Given an invalid request, nonexistent task or unavailable database, when an affected operation is attempted, then the service reports failure and does not report a failed mutation as successful.
- **AC-F02-001:** Given the service contains tasks, when the operator opens or refreshes the list, then all tasks are displayed with identity, title, priority and status; if none exist, an empty state is shown.
- **AC-F02-002:** Given valid task entry, when the operator saves, then a pending task with the entered title and priority is created; invalid input identifies the problem and permits correction.
- **AC-F03-001:** Given a listed task, when the operator changes its status, then the selected task reflects the requested pending or completed state.
- **AC-F03-002:** Given a listed task, when the operator removes it, then that task is no longer listed; an unsuccessful operation is reported and can be retried or refreshed.
- **AC-F04-001:** Given persisted tasks of known statuses, priorities and completion times, when statistics are requested, then SQL Server queries return the current total, the mean priority of pending tasks and the count of currently completed tasks within the defined rolling seven-day period.
- **AC-F04-002:** Given no pending tasks, when statistics are displayed, then the average is explicitly unavailable; when no tasks qualify for a count, that count is zero.
- **AC-F05-001:** Given the repository and documented prerequisites, when the shared `.groupproj` is opened in the Delphi IDE, then both projects are available simultaneously, with Part 1 and Part 2 developed in their respective designated directories.
- **AC-F05-002:** Given the developer handoff, when an evaluator reads it, then the task data structure, setup, configuration requirements and steps to run both parts are described without secret values.

## 11. Integration acceptance criteria

- **IAC-J01-001:** Given the operator saves valid task entry, when the task list is shown again, then it contains that same task with its submitted values and pending status as returned by the service.
- **IAC-J01-002:** Given a service failure during task creation, when the operator attempts to save, then the failure is visible, entered values remain available for correction or retry, and the task is not presented as successfully created.
- **IAC-J02-001:** Given multiple listed tasks, when the operator changes or removes one, then the service applies the action to the selected identity and the refreshed list shows the resulting state.
- **IAC-J02-002:** Given a task is completed, returned to pending, completed again or deleted, when the operator requests statistics, then the list and aggregate values agree with the persisted state and the stated completion-time rules.
- **IAC-J02-003:** Given a selected task has disappeared or the service fails, when an action or statistics request is made, then the operator sees an error and can return to the list and refresh or retry.
- **IAC-J03-001:** Given tasks were successfully saved, when the client and service are restarted and the client reconnects, then the list and statistics reflect the persisted service data without local task persistence.
- **IAC-J04-001:** Given both projects are opened through the group and configured as documented, when the evaluator runs the service and client, then the client can display and modify the service's tasks and request its statistics.
