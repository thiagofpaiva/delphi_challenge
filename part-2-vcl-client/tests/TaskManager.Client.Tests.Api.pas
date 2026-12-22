unit TaskManager.Client.Tests.Api;

interface

uses
  System.SysUtils,
  System.DateUtils,
  System.JSON,
  DUnitX.TestFramework,
  TaskManager.Client.Types,
  TaskManager.Client.Ports,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.TaskApiClient,
  TaskManager.Client.Tests.Support;

type
  [TestFixture]
  TTaskApiClientTests = class
  private
    FTransport: TFakeHttpTransport;
    FClient: ITaskApi;
    procedure SetResponse(const AStatus: Integer; const ABody: string);
    procedure ExpectListProtocolError(const ABody: string);
    procedure AssertSingleTaskBodyParses(const AResponseBody: string);
    procedure ExpectStatisticsProtocolError(const ABody: string);
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure ListTasksReturnsEmptyArray;
    [Test]
    procedure ListTasksParsesAllFields;
    [Test]
    procedure ListTasksIgnoresUnknownFields;
    [Test]
    procedure ListTasksRejectsMalformedJsonAndWrongRoot;
    [Test]
    procedure ListTasksRejectsTrailingGarbage;
    [Test]
    procedure ListTasksRejectsInvalidTaskFields;
    [Test]
    procedure CreateTaskSendsExpectedJsonAndParsesResponse;
    [Test]
    procedure CreateTaskSerializesEmptyTitleAndZeroPriority;
    [Test]
    procedure CreateTaskRejectsMalformedSuccessBody;
    [Test]
    procedure CreateTaskMapsValidationErrorDetails;
    [Test]
    procedure Error401MapsToSafeUnauthorizedMessage;
    [Test]
    procedure Error503MapsDatabaseUnavailable;
    [Test]
    procedure Error503MapsServiceUnavailable;
    [Test]
    procedure Error404SuggestsConfigurationCheck;
    [Test]
    procedure Error500AndUnknownCodesAreMapped;
    [Test]
    procedure MalformedErrorBodyFallsBackToStatus;
    [Test]
    procedure ValidationErrorWithoutDetailsIsStillValidationException;
    [Test]
    procedure TransportFailurePropagatesAsTransportException;
    [Test]
    procedure ChangeStatusSendsPatchAndParsesUpdatedTask;
    [Test]
    procedure ChangeStatusToPendingSendsPending;
    [Test]
    procedure ChangeStatusRejectsMismatchedIdentityOrStatus;
    [Test]
    procedure ChangeStatusMapsNotFoundError;
    [Test]
    procedure DeleteTaskSendsDeleteAndAccepts204;
    [Test]
    procedure DeleteTaskMapsNotFoundAndServerErrors;
    [Test]
    procedure GetStatisticsParsesNumberAverage;
    [Test]
    procedure GetStatisticsParsesNullAverageAsUnavailable;
    [Test]
    procedure GetStatisticsMapsErrors;
    [Test]
    procedure GetStatisticsRejectsMalformedResponses;
  end;

implementation

procedure TTaskApiClientTests.SetUp;
begin
  FTransport := TFakeHttpTransport.Create;
  FClient := TTaskApiClient.Create(FTransport);
end;

procedure TTaskApiClientTests.TearDown;
begin
  FClient := nil;
  FTransport.Free;
end;

procedure TTaskApiClientTests.SetResponse(const AStatus: Integer;
  const ABody: string);
begin
  FTransport.StatusCode := AStatus;
  FTransport.ResponseBody := ABody;
end;

procedure TTaskApiClientTests.ExpectListProtocolError(const ABody: string);
var
  LCapture: TErrorCapture;
begin
  SetResponse(200, ABody);
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised, 'Expected protocol error for body: ' + ABody);
  Assert.AreEqual('ETaskApiProtocolException', LCapture.ClassName);
  Assert.AreEqual('PROTOCOL_ERROR', LCapture.ErrorCode);
  Assert.AreEqual(200, LCapture.HttpStatus);
end;

procedure TTaskApiClientTests.AssertSingleTaskBodyParses(
  const AResponseBody: string);
var
  LCapture: TErrorCapture;
begin
  SetResponse(201, AResponseBody);
  LCapture := CaptureError(
    procedure
    begin
      FClient.CreateTask('Tarefa', 1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiProtocolException', LCapture.ClassName);
  Assert.AreEqual('PROTOCOL_ERROR', LCapture.ErrorCode);
  Assert.AreEqual(201, LCapture.HttpStatus);
end;

procedure TTaskApiClientTests.ExpectStatisticsProtocolError(const ABody: string);
var
  LCapture: TErrorCapture;
begin
  SetResponse(200, ABody);
  LCapture := CaptureError(
    procedure
    begin
      FClient.GetStatistics;
    end);
  Assert.IsTrue(LCapture.Raised,
    'Expected statistics protocol error for body: ' + ABody);
  Assert.AreEqual('ETaskApiProtocolException', LCapture.ClassName);
  Assert.AreEqual('PROTOCOL_ERROR', LCapture.ErrorCode);
  Assert.AreEqual(200, LCapture.HttpStatus);
end;

procedure TTaskApiClientTests.ListTasksReturnsEmptyArray;
var
  LTasks: TTaskItems;
begin
  SetResponse(200, '[]');
  LTasks := FClient.ListTasks;
  Assert.AreEqual(0, Length(LTasks));
  Assert.AreEqual(1, FTransport.CallCount);
  Assert.AreEqual('GET', FTransport.LastMethod);
  Assert.AreEqual('/tasks', FTransport.LastPath);
  Assert.AreEqual('', FTransport.LastBody);
end;

procedure TTaskApiClientTests.ListTasksParsesAllFields;
var
  LTasks: TTaskItems;
  LExpectedUtc: TDateTime;
  LBody: string;
begin
  LBody := '[{"id":1,"title":"Revisar contrato","priority":2,' +
    '"status":"PENDING","completedAt":null},' +
    '{"id":2,"title":"Relatório çãé 漢字","priority":10,' +
    '"status":"COMPLETED","completedAt":"2026-12-22T14:37:55.598Z"}]';
  SetResponse(200, LBody);
  LTasks := FClient.ListTasks;
  Assert.AreEqual(2, Length(LTasks));
  Assert.AreEqual(1, LTasks[0].Id);
  Assert.AreEqual('Revisar contrato', LTasks[0].Title);
  Assert.AreEqual(2, LTasks[0].Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LTasks[0].Status));
  Assert.IsFalse(LTasks[0].HasCompletedAt);
  Assert.IsTrue(LTasks[0].CompletedAtUtc = 0);

  Assert.AreEqual(2, LTasks[1].Id);
  Assert.AreEqual('Relatório çãé 漢字', LTasks[1].Title);
  Assert.AreEqual(10, LTasks[1].Priority);
  Assert.AreEqual(Ord(ctsCompleted), Ord(LTasks[1].Status));
  Assert.IsTrue(LTasks[1].HasCompletedAt);
  Assert.IsTrue(TryISO8601ToDate('2026-12-22T14:37:55.598Z',
    LExpectedUtc, True));
  Assert.AreEqual(LExpectedUtc, LTasks[1].CompletedAtUtc);
end;

procedure TTaskApiClientTests.ListTasksIgnoresUnknownFields;
var
  LTasks: TTaskItems;
begin
  SetResponse(200, '[{"id":3,"title":"Futuro","priority":0,' +
    '"status":"PENDING","completedAt":null,"extra":"ignored","nested":{}}]');
  LTasks := FClient.ListTasks;
  Assert.AreEqual(1, Length(LTasks));
  Assert.AreEqual(3, LTasks[0].Id);
end;

procedure TTaskApiClientTests.ListTasksRejectsMalformedJsonAndWrongRoot;
begin
  ExpectListProtocolError('');
  ExpectListProtocolError('not json');
  ExpectListProtocolError('{}');
  ExpectListProtocolError('{"id":1}');
  ExpectListProtocolError('null');
  ExpectListProtocolError('[1,2]');
  ExpectListProtocolError('[null]');
end;

procedure TTaskApiClientTests.ListTasksRejectsTrailingGarbage;
begin
  ExpectListProtocolError('[] garbage');
end;

procedure TTaskApiClientTests.ListTasksRejectsInvalidTaskFields;
begin
  ExpectListProtocolError(
    '[{"id":0,"title":"A","priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":"1","title":"A","priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1.5,"title":"A","priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"title":"A","priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":5,"priority":1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":-1,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":1.5,"status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":"1","status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","status":"PENDING","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":1,"status":"pending","completedAt":null}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":1,"status":"PENDING"}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":1,"status":"PENDING","completedAt":123}]');
  ExpectListProtocolError(
    '[{"id":1,"title":"A","priority":1,"status":"COMPLETED",' +
    '"completedAt":"2026-12-22"}]');
  ExpectListProtocolError(
    '[{"id":2147483648,"title":"A","priority":1,"status":"PENDING",' +
    '"completedAt":null}]');
end;

procedure TTaskApiClientTests.CreateTaskSendsExpectedJsonAndParsesResponse;
var
  LTitle: string;
  LBodyJson: TJSONValue;
  LObject: TJSONObject;
  LCreated: TTaskItem;
begin
  LTitle := '  Revisar "contrato" \ çã 漢字  ';
  SetResponse(201, '{"id":7,"title":"Revisar \"contrato\" \\ çã 漢字",' +
    '"priority":42,"status":"PENDING","completedAt":null}');
  LCreated := FClient.CreateTask(LTitle, 42);

  Assert.AreEqual(1, FTransport.CallCount);
  Assert.AreEqual('POST', FTransport.LastMethod);
  Assert.AreEqual('/tasks', FTransport.LastPath);
  LBodyJson := TJSONObject.ParseJSONValue(FTransport.LastBody);
  Assert.IsNotNull(LBodyJson);
  try
    Assert.IsTrue(LBodyJson is TJSONObject);
    LObject := TJSONObject(LBodyJson);
    Assert.AreEqual(LTitle, TJSONObject(LBodyJson).GetValue('title').Value);
    Assert.AreEqual(42, TJSONNumber(LObject.GetValue('priority')).AsInt);
  finally
    LBodyJson.Free;
  end;

  Assert.AreEqual(7, LCreated.Id);
  Assert.AreEqual('Revisar "contrato" \ çã 漢字', LCreated.Title);
  Assert.AreEqual(42, LCreated.Priority);
  Assert.AreEqual(Ord(ctsPending), Ord(LCreated.Status));
  Assert.IsFalse(LCreated.HasCompletedAt);
end;

procedure TTaskApiClientTests.CreateTaskSerializesEmptyTitleAndZeroPriority;
var
  LBodyJson: TJSONValue;
  LObject: TJSONObject;
begin
  SetResponse(201, '{"id":1,"title":"","priority":0,"status":"PENDING",' +
    '"completedAt":null}');
  FClient.CreateTask('', 0);
  LBodyJson := TJSONObject.ParseJSONValue(FTransport.LastBody);
  Assert.IsNotNull(LBodyJson);
  try
    LObject := TJSONObject(LBodyJson);
    Assert.IsNotNull(LObject.GetValue('title'),
      'Empty title must still be serialized for server validation.');
    Assert.AreEqual('', LObject.GetValue('title').Value);
    Assert.IsNotNull(LObject.GetValue('priority'));
    Assert.AreEqual(0, TJSONNumber(LObject.GetValue('priority')).AsInt);
  finally
    LBodyJson.Free;
  end;
end;

procedure TTaskApiClientTests.CreateTaskRejectsMalformedSuccessBody;
begin
  AssertSingleTaskBodyParses('');
  AssertSingleTaskBodyParses('not json');
  AssertSingleTaskBodyParses('[]');
  AssertSingleTaskBodyParses('{"id":1}');
  AssertSingleTaskBodyParses('{"id":1,"title":"A","priority":1,' +
    '"status":"PENDING"}');
  AssertSingleTaskBodyParses('{"id":1,"title":"A","priority":1.5,' +
    '"status":"PENDING","completedAt":null}');
  AssertSingleTaskBodyParses('{"id":1,"title":"A","priority":1,' +
    '"status":"UNKNOWN","completedAt":null}');
  AssertSingleTaskBodyParses('{"id":1,"title":"A","priority":1,' +
    '"status":"COMPLETED","completedAt":"bad-date"}');
end;

procedure TTaskApiClientTests.CreateTaskMapsValidationErrorDetails;
var
  LBody: string;
  LCapture: TErrorCapture;
begin
  LBody := '{"error":{"code":"VALIDATION_ERROR",' +
    '"message":"The request contains invalid values.","details":[' +
    '{"field":"title","message":"Title is required."},' +
    '{"field":"priority","message":"Priority must be between 0 and 2147483647."}]}}';
  SetResponse(400, LBody);
  LCapture := CaptureError(
    procedure
    begin
      FClient.CreateTask('', -1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiValidationException', LCapture.ClassName);
  Assert.AreEqual(400, LCapture.HttpStatus);
  Assert.AreEqual('VALIDATION_ERROR', LCapture.ErrorCode);
  Assert.IsTrue(Pos('inválidos', LCapture.MessageText) > 0);
  Assert.AreEqual(2, Length(LCapture.Issues));
  Assert.AreEqual('title', LCapture.Issues[0].FieldName);
  Assert.AreEqual('Title is required.', LCapture.Issues[0].Message);
  Assert.AreEqual('priority', LCapture.Issues[1].FieldName);
  Assert.AreEqual('Priority must be between 0 and 2147483647.',
    LCapture.Issues[1].Message);
end;

procedure TTaskApiClientTests.Error401MapsToSafeUnauthorizedMessage;
var
  LCapture: TErrorCapture;
begin
  SetResponse(401, '{"error":{"code":"UNAUTHORIZED","message":' +
    '"A valid X-API-Key header is required."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(401, LCapture.HttpStatus);
  Assert.AreEqual('UNAUTHORIZED', LCapture.ErrorCode);
  Assert.IsTrue(Pos('TASK_CLIENT_API_KEY', LCapture.MessageText) > 0);
  Assert.IsTrue(Pos('401', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.Error503MapsDatabaseUnavailable;
var
  LCapture: TErrorCapture;
begin
  SetResponse(503, '{"error":{"code":"DATABASE_UNAVAILABLE",' +
    '"message":"Task storage is unavailable. Please try again later."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(503, LCapture.HttpStatus);
  Assert.AreEqual('DATABASE_UNAVAILABLE', LCapture.ErrorCode);
  Assert.IsTrue(Pos('banco de dados', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.Error503MapsServiceUnavailable;
var
  LCapture: TErrorCapture;
begin
  SetResponse(503, '{"error":{"code":"SERVICE_UNAVAILABLE",' +
    '"message":"Too many connections."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(503, LCapture.HttpStatus);
  Assert.AreEqual('SERVICE_UNAVAILABLE', LCapture.ErrorCode);
  Assert.IsTrue(Pos('indisponível', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.Error404SuggestsConfigurationCheck;
var
  LCapture: TErrorCapture;
begin
  SetResponse(404, '{"error":{"code":"NOT_FOUND",' +
    '"message":"Resource not found."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);
  Assert.IsTrue(Pos('TASK_CLIENT_BASE_URL', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.Error500AndUnknownCodesAreMapped;
var
  LCapture: TErrorCapture;
begin
  SetResponse(500, '{"error":{"code":"INTERNAL_ERROR",' +
    '"message":"An unexpected error occurred."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(500, LCapture.HttpStatus);
  Assert.AreEqual('INTERNAL_ERROR', LCapture.ErrorCode);
  Assert.IsTrue(Pos('HTTP 500', LCapture.MessageText) > 0);

  SetResponse(418, '{"error":{"code":"TEAPOT","message":"Short and stout."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(418, LCapture.HttpStatus);
  Assert.AreEqual('TEAPOT', LCapture.ErrorCode);
  Assert.IsTrue(Pos('TEAPOT', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.MalformedErrorBodyFallsBackToStatus;
var
  LCapture: TErrorCapture;
begin
  SetResponse(503, '<html>bad gateway</html>');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(503, LCapture.HttpStatus);
  Assert.AreEqual('', LCapture.ErrorCode);
  Assert.IsTrue(Pos('HTTP 503', LCapture.MessageText) > 0);
  Assert.IsFalse(Pos('html', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.ValidationErrorWithoutDetailsIsStillValidationException;
var
  LCapture: TErrorCapture;
begin
  SetResponse(400, '{"error":{"code":"VALIDATION_ERROR",' +
    '"message":"The request contains invalid values."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.CreateTask('x', 1);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiValidationException', LCapture.ClassName);
  Assert.AreEqual(400, LCapture.HttpStatus);
  Assert.AreEqual('VALIDATION_ERROR', LCapture.ErrorCode);
  Assert.AreEqual(0, Length(LCapture.Issues));
end;

procedure TTaskApiClientTests.TransportFailurePropagatesAsTransportException;
var
  LCapture: TErrorCapture;
begin
  FTransport.ErrorKind := fekTransport;
  FTransport.ErrorMessage :=
    'Serviço indisponível: não foi possível comunicar com o serviço.';
  LCapture := CaptureError(
    procedure
    begin
      FClient.ListTasks;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
  Assert.AreEqual(FTransport.ErrorMessage, LCapture.MessageText);
  Assert.AreEqual(1, FTransport.CallCount);
end;

procedure TTaskApiClientTests.ChangeStatusSendsPatchAndParsesUpdatedTask;
var
  LUpdated: TTaskItem;
  LBodyJson: TJSONValue;
  LObject: TJSONObject;
begin
  SetResponse(200, '{"id":5,"title":"Contrato","priority":2,' +
    '"status":"COMPLETED","completedAt":"2026-12-22T14:37:55.598Z"}');
  LUpdated := FClient.ChangeTaskStatus(5, ctsCompleted);
  Assert.AreEqual(1, FTransport.CallCount);
  Assert.AreEqual('PATCH', FTransport.LastMethod);
  Assert.AreEqual('/tasks/5/status', FTransport.LastPath);
  LBodyJson := TJSONObject.ParseJSONValue(FTransport.LastBody);
  Assert.IsNotNull(LBodyJson);
  try
    Assert.IsTrue(LBodyJson is TJSONObject);
    LObject := TJSONObject(LBodyJson);
    Assert.IsNotNull(LObject.GetValue('status'));
    Assert.AreEqual('COMPLETED', LObject.GetValue('status').Value);
  finally
    LBodyJson.Free;
  end;
  Assert.AreEqual(5, LUpdated.Id);
  Assert.AreEqual('Contrato', LUpdated.Title);
  Assert.AreEqual(2, LUpdated.Priority);
  Assert.AreEqual(Ord(ctsCompleted), Ord(LUpdated.Status));
  Assert.IsTrue(LUpdated.HasCompletedAt);
end;

procedure TTaskApiClientTests.ChangeStatusToPendingSendsPending;
var
  LUpdated: TTaskItem;
  LBodyJson: TJSONValue;
begin
  SetResponse(200, '{"id":8,"title":"Voltar","priority":0,' +
    '"status":"PENDING","completedAt":null}');
  LUpdated := FClient.ChangeTaskStatus(8, ctsPending);
  Assert.AreEqual('PATCH', FTransport.LastMethod);
  Assert.AreEqual('/tasks/8/status', FTransport.LastPath);
  LBodyJson := TJSONObject.ParseJSONValue(FTransport.LastBody);
  Assert.IsNotNull(LBodyJson);
  try
    Assert.AreEqual('PENDING',
      TJSONObject(LBodyJson).GetValue('status').Value);
  finally
    LBodyJson.Free;
  end;
  Assert.AreEqual(8, LUpdated.Id);
  Assert.AreEqual(Ord(ctsPending), Ord(LUpdated.Status));
  Assert.IsFalse(LUpdated.HasCompletedAt);
end;

procedure TTaskApiClientTests.ChangeStatusRejectsMismatchedIdentityOrStatus;
var
  LCapture: TErrorCapture;
begin
  SetResponse(200, '{"id":6,"title":"Outra","priority":1,' +
    '"status":"COMPLETED","completedAt":"2026-12-22T14:37:55.598Z"}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ChangeTaskStatus(5, ctsCompleted);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiProtocolException', LCapture.ClassName);
  Assert.AreEqual('PROTOCOL_ERROR', LCapture.ErrorCode);
  Assert.AreEqual(200, LCapture.HttpStatus);

  SetResponse(200, '{"id":5,"title":"Contrato","priority":1,' +
    '"status":"PENDING","completedAt":null}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ChangeTaskStatus(5, ctsCompleted);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiProtocolException', LCapture.ClassName);
  Assert.AreEqual('PROTOCOL_ERROR', LCapture.ErrorCode);
end;

procedure TTaskApiClientTests.ChangeStatusMapsNotFoundError;
var
  LCapture: TErrorCapture;
begin
  SetResponse(404, '{"error":{"code":"NOT_FOUND",' +
    '"message":"Task 5 was not found."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.ChangeTaskStatus(5, ctsCompleted);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);
  Assert.IsTrue(Pos('404', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.DeleteTaskSendsDeleteAndAccepts204;
begin
  SetResponse(204, '');
  FClient.DeleteTask(9);
  Assert.AreEqual(1, FTransport.CallCount);
  Assert.AreEqual('DELETE', FTransport.LastMethod);
  Assert.AreEqual('/tasks/9', FTransport.LastPath);
  Assert.AreEqual('', FTransport.LastBody);
end;

procedure TTaskApiClientTests.DeleteTaskMapsNotFoundAndServerErrors;
var
  LCapture: TErrorCapture;
begin
  SetResponse(404, '{"error":{"code":"NOT_FOUND",' +
    '"message":"Task 9 was not found."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.DeleteTask(9);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);

  SetResponse(503, '{"error":{"code":"DATABASE_UNAVAILABLE",' +
    '"message":"Task storage is unavailable."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.DeleteTask(9);
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(503, LCapture.HttpStatus);
  Assert.AreEqual('DATABASE_UNAVAILABLE', LCapture.ErrorCode);
  Assert.IsTrue(Pos('banco de dados', LCapture.MessageText) > 0);
end;

procedure TTaskApiClientTests.GetStatisticsParsesNumberAverage;
var
  LStats: TTaskStatistics;
begin
  SetResponse(200, '{"totalTasks":3,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":1}');
  LStats := FClient.GetStatistics;
  Assert.AreEqual(1, FTransport.CallCount);
  Assert.AreEqual('GET', FTransport.LastMethod);
  Assert.AreEqual('/statistics', FTransport.LastPath);
  Assert.AreEqual('', FTransport.LastBody);
  Assert.AreEqual(3, LStats.TotalTasks);
  Assert.IsTrue(LStats.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStats.AveragePendingPriority - 2.5) < 0.0001);
  Assert.AreEqual(1, LStats.RecentlyCompletedLast7Days);

  SetResponse(200, '{"totalTasks":2,"averagePendingPriority":7,' +
    '"recentlyCompletedLast7Days":0}');
  LStats := FClient.GetStatistics;
  Assert.IsTrue(LStats.HasAveragePendingPriority);
  Assert.IsTrue(Abs(LStats.AveragePendingPriority - 7.0) < 0.0001);
  Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days);
end;

procedure TTaskApiClientTests.GetStatisticsParsesNullAverageAsUnavailable;
var
  LStats: TTaskStatistics;
begin
  SetResponse(200, '{"totalTasks":0,"averagePendingPriority":null,' +
    '"recentlyCompletedLast7Days":0}');
  LStats := FClient.GetStatistics;
  Assert.AreEqual(0, LStats.TotalTasks);
  Assert.IsFalse(LStats.HasAveragePendingPriority,
    'Null average must be represented as unavailable, not zero.');
  Assert.IsTrue(LStats.AveragePendingPriority = 0,
    'Unused numeric value stays neutral when unavailable.');
  Assert.AreEqual(0, LStats.RecentlyCompletedLast7Days);
end;

procedure TTaskApiClientTests.GetStatisticsMapsErrors;
var
  LCapture: TErrorCapture;
begin
  SetResponse(503, '{"error":{"code":"DATABASE_UNAVAILABLE",' +
    '"message":"Task storage is unavailable."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.GetStatistics;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiException', LCapture.ClassName);
  Assert.AreEqual(503, LCapture.HttpStatus);
  Assert.AreEqual('DATABASE_UNAVAILABLE', LCapture.ErrorCode);
  Assert.IsTrue(Pos('banco de dados', LCapture.MessageText) > 0);

  SetResponse(404, '{"error":{"code":"NOT_FOUND",' +
    '"message":"Resource not found."}}');
  LCapture := CaptureError(
    procedure
    begin
      FClient.GetStatistics;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual(404, LCapture.HttpStatus);
  Assert.AreEqual('NOT_FOUND', LCapture.ErrorCode);

  FTransport.ErrorKind := fekTransport;
  FTransport.ErrorMessage :=
    'Serviço indisponível: não foi possível comunicar com o serviço.';
  LCapture := CaptureError(
    procedure
    begin
      FClient.GetStatistics;
    end);
  Assert.IsTrue(LCapture.Raised);
  Assert.AreEqual('ETaskApiTransportException', LCapture.ClassName);
end;

procedure TTaskApiClientTests.GetStatisticsRejectsMalformedResponses;
begin
  ExpectStatisticsProtocolError('');
  ExpectStatisticsProtocolError('not json');
  ExpectStatisticsProtocolError('[]');
  ExpectStatisticsProtocolError('{}');
  ExpectStatisticsProtocolError(
    '{"averagePendingPriority":2.5,"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":2.5}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":"3","averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":-1,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":1.5,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":"2.5",' +
    '"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":-1,' +
    '"recentlyCompletedLast7Days":1}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":"1"}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":-2}');
  ExpectStatisticsProtocolError(
    '{"totalTasks":3,"averagePendingPriority":2.5,' +
    '"recentlyCompletedLast7Days":1} garbage');
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskApiClientTests);

end.
