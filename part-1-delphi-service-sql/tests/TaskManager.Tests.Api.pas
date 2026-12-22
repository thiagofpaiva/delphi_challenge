unit TaskManager.Tests.Api;

interface

uses
  System.SysUtils,
  System.JSON,
  DUnitX.TestFramework,
  TaskManager.Domain.Task,
  TaskManager.Application.Ports,
  TaskManager.Application.TaskService,
  TaskManager.Api.Types,
  TaskManager.Api.Controller,
  TaskManager.Api.Json,
  TaskManager.Tests.Support;

type
  [TestFixture]
  TTaskApiControllerTests = class
  private
    FRepository: TInMemoryTaskRepository;
    FService: ITaskService;
    FController: TTaskApiController;
    function Send(const AMethod, APath, ABody: string;
      const AContentType: string = 'application/json';
      const AApiKey: string = ''): THttpResponse;
    function TaskField(const AResponse: THttpResponse;
      const AName: string): string;
    procedure AssertValidationError(const AResponse: THttpResponse;
      const AExpectedField: string);
  public
    [Setup]
    procedure SetUp;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure ListTasksReturnsEmptyArray;
    [Test]
    procedure ListTasksReturnsPersistedTaskFields;
    [Test]
    procedure CreateTaskReturns201AndLocation;
    [Test]
    procedure CreateTaskTrimsTitleAndHandlesUnicodeAndEscaping;
    [Test]
    procedure CreateTaskRejectsMalformedJson;
    [Test]
    procedure CreateTaskRejectsNonObjectJson;
    [Test]
    procedure CreateTaskRejectsValidationErrors;
    [Test]
    procedure CreateTaskValidationDetailsIdentifyFields;
    [Test]
    procedure CreateTaskRejectsUnsupportedMediaTypeAndOversizeBody;
    [Test]
    procedure GetTaskByIdAndInvalidOrMissingId;
    [Test]
    procedure ChangeStatusEnforcesContractAndCompletionTimestamp;
    [Test]
    procedure ChangeStatusRejectsInvalidPayloads;
    [Test]
    procedure DeleteTaskReturns204Then404;
    [Test]
    procedure RoutingAndMethodErrorsUseStandardErrors;
    [Test]
    procedure StatisticsReturnsAggregatesAndNullAverage;
    [Test]
    procedure StatisticsHandlesMethodRoutingAndStorageFailure;
    [Test]
    procedure ApiKeyIsEnforcedWhenConfigured;
    [Test]
    procedure StorageFailureMapsTo503WithoutFalseSuccess;
    [Test]
    procedure UnexpectedFailureMapsTo500WithoutLeakingInternalDetails;
    [Test]
    procedure DeeplyNestedJsonIsRejectedWithoutBreakingService;
    [Test]
    procedure BracketsInsideStringsDoNotTriggerDepthLimit;
  end;

implementation

{ TTaskApiControllerTests }

procedure TTaskApiControllerTests.SetUp;
begin
  FRepository := TInMemoryTaskRepository.Create;
  FService := TTaskService.Create(FRepository);
  FController := TTaskApiController.Create(FService, '');
end;

procedure TTaskApiControllerTests.TearDown;
begin
  FController.Free;
  FService := nil;
  FRepository := nil;
end;

function TTaskApiControllerTests.Send(const AMethod, APath, ABody: string;
  const AContentType: string; const AApiKey: string): THttpResponse;
begin
  Result := FController.Handle(
    MakeRequest(AMethod, APath, ABody, AContentType, AApiKey));
end;

function TTaskApiControllerTests.TaskField(const AResponse: THttpResponse;
  const AName: string): string;
var
  LValue: TJSONValue;
begin
  Result := '';
  LValue := ResponseBodyValue(AResponse, AName);
  if LValue = nil then
    Exit;
  try
    if LValue is TJSONNull then
      Result := ''
    else
      Result := LValue.Value;
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.AssertValidationError(
  const AResponse: THttpResponse; const AExpectedField: string);
var
  LValue: TJSONValue;
  LObject, LError: TJSONObject;
  LDetails: TJSONArray;
  LFound: Boolean;
  I: Integer;
begin
  AssertErrorResponse(AResponse, 400, 'VALIDATION_ERROR');
  LValue := TJSONObject.ParseJSONValue(AResponse.Body);
  try
    Assert.IsNotNull(LValue);
    LObject := TJSONObject(LValue);
    LError := TJSONObject(LObject.GetValue('error'));
    LFound := False;
    if LError.GetValue('details') is TJSONArray then
    begin
      LDetails := TJSONArray(LError.GetValue('details'));
      for I := 0 to LDetails.Count - 1 do
        if LDetails.Items[I] is TJSONObject then
          if TJSONObject(LDetails.Items[I]).GetValue('field').Value =
            AExpectedField then
            LFound := True;
    end;
    Assert.IsTrue(LFound,
      'Expected validation detail for field ' + AExpectedField);
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.ListTasksReturnsEmptyArray;
var
  LResponse: THttpResponse;
begin
  LResponse := Send('GET', '/api/v1/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual(API_JSON_CONTENT_TYPE, LResponse.ContentType);
  Assert.AreEqual('[]', LResponse.Body);
end;

procedure TTaskApiControllerTests.ListTasksReturnsPersistedTaskFields;
var
  LResponse: THttpResponse;
  LValue: TJSONValue;
  LArray: TJSONArray;
  LTask: TJSONObject;
  LCompletedAt: TDateTime;
begin
  LCompletedAt := EncodeDate(2026, 1, 15) + EncodeTime(12, 34, 56, 789);
  FRepository.Seed('Alpha', 2);
  FRepository.Seed('Beta', 5, tsCompleted, True, LCompletedAt);

  LResponse := Send('GET', '/api/v1/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONArray);
    LArray := TJSONArray(LValue);
    Assert.AreEqual(2, LArray.Count);

    LTask := TJSONObject(LArray.Items[0]);
    Assert.AreEqual(1, TJSONNumber(LTask.GetValue('id')).AsInt);
    Assert.AreEqual('Alpha', LTask.GetValue('title').Value);
    Assert.AreEqual(2, TJSONNumber(LTask.GetValue('priority')).AsInt);
    Assert.AreEqual('PENDING', LTask.GetValue('status').Value);
    Assert.IsTrue(LTask.GetValue('completedAt') is TJSONNull);

    LTask := TJSONObject(LArray.Items[1]);
    Assert.AreEqual('Beta', LTask.GetValue('title').Value);
    Assert.AreEqual('COMPLETED', LTask.GetValue('status').Value);
    Assert.AreEqual('2026-01-15T12:34:56.789Z',
      LTask.GetValue('completedAt').Value);
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.CreateTaskReturns201AndLocation;
var
  LResponse: THttpResponse;
  LValue: TJSONValue;
  LTask: TJSONObject;
begin
  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"  New task  ","priority":5}');
  Assert.AreEqual(201, LResponse.StatusCode);
  Assert.AreEqual(API_JSON_CONTENT_TYPE, LResponse.ContentType);
  Assert.AreEqual('/api/v1/tasks/1',
    ResponseHeaderValue(LResponse, 'Location'));

  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONObject);
    LTask := TJSONObject(LValue);
    Assert.AreEqual(1, TJSONNumber(LTask.GetValue('id')).AsInt);
    Assert.AreEqual('New task', LTask.GetValue('title').Value);
    Assert.AreEqual(5, TJSONNumber(LTask.GetValue('priority')).AsInt);
    Assert.AreEqual('PENDING', LTask.GetValue('status').Value);
    Assert.IsTrue(TaskField(LResponse, 'completedAt') = '');
    Assert.IsTrue(LTask.GetValue('completedAt') is TJSONNull);
  finally
    LValue.Free;
  end;

  Assert.AreEqual(1, Length(FService.ListTasks));
  Assert.AreEqual('New task', FService.ListTasks[0].Title);
end;

procedure TTaskApiControllerTests.CreateTaskTrimsTitleAndHandlesUnicodeAndEscaping;
var
  LTitle, LBody: string;
  LResponse: THttpResponse;
  LValue: TJSONValue;
begin
  LTitle := 'A' + #$00E7 + #$00E3 + 'o "caf' + #$00E9 + '" ' +
    #$65E5 + #$672C;
  LBody := '{"title":' + JsonQuote('  ' + LTitle + '  ') +
    ',"priority":1}';
  LResponse := Send('POST', '/api/v1/tasks', LBody);
  Assert.AreEqual(201, LResponse.StatusCode);
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONObject);
    Assert.AreEqual(LTitle, TJSONObject(LValue).GetValue('title').Value);
  finally
    LValue.Free;
  end;

  LBody := '{"title":"He said \"hi\" \\ done","priority":2}';
  LResponse := Send('POST', '/api/v1/tasks', LBody);
  Assert.AreEqual(201, LResponse.StatusCode);
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONObject);
    Assert.AreEqual('He said "hi" \ done',
      TJSONObject(LValue).GetValue('title').Value);
  finally
    LValue.Free;
  end;

  LResponse := Send('GET', '/api/v1/tasks', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONArray);
    Assert.AreEqual(2, TJSONArray(LValue).Count);
    Assert.AreEqual(LTitle,
      TJSONObject(TJSONArray(LValue).Items[0]).GetValue('title').Value);
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.CreateTaskRejectsMalformedJson;
var
  LResponse: THttpResponse;
begin
  LResponse := Send('POST', '/api/v1/tasks', '');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('POST', '/api/v1/tasks', '{bad');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('POST', '/api/v1/tasks', '{"title":');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('POST', '/api/v1/tasks', 'not json');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1} trailing');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('POST', '/api/v1/tasks', '   ');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskApiControllerTests.CreateTaskRejectsNonObjectJson;
var
  LResponse: THttpResponse;
begin
  LResponse := Send('POST', '/api/v1/tasks', '[]');
  AssertValidationError(LResponse, 'body');

  LResponse := Send('POST', '/api/v1/tasks', 'null');
  AssertValidationError(LResponse, 'body');

  LResponse := Send('POST', '/api/v1/tasks', '"text"');
  AssertValidationError(LResponse, 'body');
end;

procedure TTaskApiControllerTests.CreateTaskRejectsValidationErrors;
var
  LResponse: THttpResponse;
  LLongTitle: string;
begin
  LLongTitle := StringOfChar('a', TASK_TITLE_MAX_LENGTH + 1);

  LResponse := Send('POST', '/api/v1/tasks', '{}');
  AssertValidationError(LResponse, 'title');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks', '{"title":"","priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks', '{"title":"   ","priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks', '{"title":"ok"}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks', '{"priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":123,"priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":"1"}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1.5}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1e2}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":-1}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":2147483648}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1,"status":"COMPLETED"}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"first","title":"second","priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1,"priority":2}');
  AssertValidationError(LResponse, 'priority');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"bad\nname","priority":1}');
  AssertValidationError(LResponse, 'title');

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"' + LLongTitle + '","priority":1}');
  AssertValidationError(LResponse, 'title');

  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskApiControllerTests.CreateTaskValidationDetailsIdentifyFields;
var
  LResponse: THttpResponse;
  LValue: TJSONValue;
  LError: TJSONObject;
  LDetails: TJSONArray;
begin
  LResponse := Send('POST', '/api/v1/tasks', '{}');
  AssertErrorResponse(LResponse, 400, 'VALIDATION_ERROR');
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(LValue is TJSONObject);
    LError := TJSONObject(TJSONObject(LValue).GetValue('error'));
    Assert.IsTrue(LError.GetValue('details') is TJSONArray);
    LDetails := TJSONArray(LError.GetValue('details'));
    Assert.AreEqual(2, LDetails.Count);
    Assert.AreEqual('title',
      TJSONObject(LDetails.Items[0]).GetValue('field').Value);
    Assert.AreEqual('priority',
      TJSONObject(LDetails.Items[1]).GetValue('field').Value);
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.CreateTaskRejectsUnsupportedMediaTypeAndOversizeBody;
var
  LResponse: THttpResponse;
  LOversizeBody: string;
begin
  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"ok","priority":1}', 'text/plain');
  AssertErrorResponse(LResponse, 415, 'UNSUPPORTED_MEDIA_TYPE');

  LOversizeBody := StringOfChar('x', API_MAX_REQUEST_BODY_BYTES + 1);
  LResponse := Send('POST', '/api/v1/tasks', LOversizeBody,
    'application/json');
  AssertErrorResponse(LResponse, 413, 'PAYLOAD_TOO_LARGE');

  Assert.AreEqual(0, Length(FService.ListTasks));
end;

procedure TTaskApiControllerTests.GetTaskByIdAndInvalidOrMissingId;
var
  LTask: TTask;
  LResponse: THttpResponse;
begin
  LTask := FRepository.Seed('Read me', 4);

  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('Read me', TaskField(LResponse, 'title'));
  Assert.AreEqual('PENDING', TaskField(LResponse, 'status'));

  LResponse := Send('GET', '/api/v1/tasks/999', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND', '999');

  LResponse := Send('GET', '/api/v1/tasks/abc', '');
  AssertValidationError(LResponse, 'id');

  LResponse := Send('GET', '/api/v1/tasks/0', '');
  AssertValidationError(LResponse, 'id');

  LResponse := Send('GET', '/api/v1/tasks/01', '');
  AssertValidationError(LResponse, 'id');

  LResponse := Send('GET', '/api/v1/tasks/-1', '');
  AssertValidationError(LResponse, 'id');

  LResponse := Send('GET', '/api/v1/tasks/2147483648', '');
  AssertValidationError(LResponse, 'id');
end;

procedure TTaskApiControllerTests.ChangeStatusEnforcesContractAndCompletionTimestamp;
var
  LTask: TTask;
  LResponse: THttpResponse;
  LFirstCompletedAt, LSecondCompletedAt: string;
  LValue: TJSONValue;
begin
  LTask := FRepository.Seed('Lifecycle', 3);

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED"}');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('COMPLETED', TaskField(LResponse, 'status'));
  LFirstCompletedAt := TaskField(LResponse, 'completedAt');
  Assert.IsTrue(Length(LFirstCompletedAt) = 24);
  Assert.IsTrue(LFirstCompletedAt[Length(LFirstCompletedAt)] = 'Z');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED"}');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual(LFirstCompletedAt, TaskField(LResponse, 'completedAt'),
    'Repeating COMPLETED must not change CompletedAt');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"PENDING"}');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('PENDING', TaskField(LResponse, 'status'));
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  try
    Assert.IsTrue(TJSONObject(LValue).GetValue('completedAt') is TJSONNull);
  finally
    LValue.Free;
  end;

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED"}');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('COMPLETED', TaskField(LResponse, 'status'));
  LSecondCompletedAt := TaskField(LResponse, 'completedAt');
  Assert.IsTrue(LSecondCompletedAt <> LFirstCompletedAt,
    'Completing again after pending must establish a new completion time');

  LResponse := Send('PATCH', '/api/v1/tasks/999/status',
    '{"status":"COMPLETED"}');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND', '999');

  LResponse := Send('PATCH', '/api/v1/tasks/abc/status',
    '{"status":"COMPLETED"}');
  AssertValidationError(LResponse, 'id');
end;

procedure TTaskApiControllerTests.ChangeStatusRejectsInvalidPayloads;
var
  LTask: TTask;
  LResponse: THttpResponse;
  LOversize: string;
begin
  LTask := FRepository.Seed('Stable', 1);

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '');
  AssertErrorResponse(LResponse, 400, 'INVALID_JSON');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '[]');
  AssertValidationError(LResponse, 'body');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"DONE"}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"completed"}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":1}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":null}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED","extra":true}');
  AssertValidationError(LResponse, 'extra');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED","status":"PENDING"}');
  AssertValidationError(LResponse, 'status');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED"}', 'text/plain');
  AssertErrorResponse(LResponse, 415, 'UNSUPPORTED_MEDIA_TYPE');

  LOversize := StringOfChar('x', API_MAX_REQUEST_BODY_BYTES + 1);
  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', LOversize, 'application/json');
  AssertErrorResponse(LResponse, 413, 'PAYLOAD_TOO_LARGE');

  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual('PENDING', TaskField(LResponse, 'status'));
end;

procedure TTaskApiControllerTests.DeleteTaskReturns204Then404;
var
  LTask: TTask;
  LResponse: THttpResponse;
begin
  LTask := FRepository.Seed('Remove me', 1);

  LResponse := Send('DELETE', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual(204, LResponse.StatusCode);
  Assert.AreEqual('', LResponse.Body);
  Assert.AreEqual('', LResponse.ContentType);

  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('DELETE', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('DELETE', '/api/v1/tasks/0', '');
  AssertValidationError(LResponse, 'id');
end;

procedure TTaskApiControllerTests.RoutingAndMethodErrorsUseStandardErrors;
var
  LResponse: THttpResponse;
  LTask: TTask;
begin
  LTask := FRepository.Seed('Routing', 1);

  LResponse := Send('GET', '/api/v1/tasks/', '');
  Assert.AreEqual(200, LResponse.StatusCode);

  LResponse := Send('GET', '/api/v1/tasks?ignored=1', '');
  Assert.AreEqual(200, LResponse.StatusCode);

  LResponse := Send('PUT', '/api/v1/tasks', '{}');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');
  Assert.AreEqual('GET, POST', ResponseHeaderValue(LResponse, 'Allow'));

  LResponse := Send('POST', '/api/v1/tasks/' + IntToStr(LTask.Id), '{}');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');
  Assert.AreEqual('GET, DELETE', ResponseHeaderValue(LResponse, 'Allow'));

  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id) + '/status',
    '');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');
  Assert.AreEqual('PATCH', ResponseHeaderValue(LResponse, 'Allow'));

  LResponse := Send('DELETE', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');

  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/unknown', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('GET', '/api/v1/tasks%3Fignored=1', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('GET', '/api/v1/tasks/1%2Fstatus', '');
  AssertValidationError(LResponse, 'id');

  LResponse := Send('GET', '/api/v1/tasks%3Fstatus', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('GET', '/api/v1/statistics', '');
  Assert.AreEqual(200, LResponse.StatusCode);

  // Future API versions use their own prefix.
  LResponse := Send('GET', '/api/v2/tasks', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  LResponse := Send('GET', '/api/v1', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');
end;

procedure TTaskApiControllerTests.StatisticsReturnsAggregatesAndNullAverage;
var
  LNow: TDateTime;
  LResponse: THttpResponse;
  LValue: TJSONValue;
  LObject: TJSONObject;
  LOriginalDecimalSeparator: Char;
begin
  LNow := EncodeDate(2026, 6, 15) + EncodeTime(12, 0, 0, 0);
  FRepository.StatisticsNowUtc := LNow;

  LResponse := Send('GET', '/api/v1/statistics', '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual(API_JSON_CONTENT_TYPE, LResponse.ContentType);
  Assert.AreEqual(
    '{"totalTasks":0,"averagePendingPriority":null,' +
    '"recentlyCompletedLast7Days":0}',
    LResponse.Body, 'Empty statistics must serialize null average');
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  Assert.IsNotNull(LValue);
  try
    Assert.IsTrue(LValue is TJSONObject);
    LObject := TJSONObject(LValue);
    Assert.AreEqual(0, TJSONNumber(LObject.GetValue('totalTasks')).AsInt);
    Assert.IsTrue(LObject.GetValue('averagePendingPriority') is TJSONNull);
    Assert.AreEqual(0,
      TJSONNumber(LObject.GetValue('recentlyCompletedLast7Days')).AsInt);
  finally
    LValue.Free;
  end;

  FRepository.Seed('Pending low', 2);
  FRepository.Seed('Pending high', 5);
  FRepository.Seed('Completed lower boundary', 0, tsCompleted, True,
    LNow - 7);
  FRepository.Seed('Completed before window', 0, tsCompleted, True,
    LNow - 7 - 1 / MSecsPerDay);
  FRepository.Seed('Completed at now', 0, tsCompleted, True, LNow);
  FRepository.Seed('Completed in future', 0, tsCompleted, True,
    LNow + 1 / MSecsPerDay);

  LOriginalDecimalSeparator := FormatSettings.DecimalSeparator;
  try
    FormatSettings.DecimalSeparator := ',';
    LResponse := Send('GET', '/api/v1/statistics', '');
  finally
    FormatSettings.DecimalSeparator := LOriginalDecimalSeparator;
  end;
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual(
    '{"totalTasks":6,"averagePendingPriority":3.5,' +
    '"recentlyCompletedLast7Days":2}',
    LResponse.Body, 'Statistics JSON must use invariant decimal separator');
  LValue := TJSONObject.ParseJSONValue(LResponse.Body);
  Assert.IsNotNull(LValue);
  try
    Assert.IsTrue(LValue is TJSONObject);
    LObject := TJSONObject(LValue);
    Assert.AreEqual(6, TJSONNumber(LObject.GetValue('totalTasks')).AsInt);
    Assert.IsTrue(Abs(
      TJSONNumber(LObject.GetValue('averagePendingPriority')).AsDouble - 3.5)
      < 0.0001);
    Assert.AreEqual(2,
      TJSONNumber(LObject.GetValue('recentlyCompletedLast7Days')).AsInt);
  finally
    LValue.Free;
  end;
end;

procedure TTaskApiControllerTests.StatisticsHandlesMethodRoutingAndStorageFailure;
var
  LResponse: THttpResponse;
begin
  LResponse := Send('GET', '/api/v1/statistics/', '');
  Assert.AreEqual(200, LResponse.StatusCode);

  LResponse := Send('GET', '/api/v1/statistics?ignored=1', '');
  Assert.AreEqual(200, LResponse.StatusCode);

  LResponse := Send('POST', '/api/v1/statistics', '{}');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');
  Assert.AreEqual('GET', ResponseHeaderValue(LResponse, 'Allow'));

  LResponse := Send('DELETE', '/api/v1/statistics', '');
  AssertErrorResponse(LResponse, 405, 'METHOD_NOT_ALLOWED');
  Assert.AreEqual('GET', ResponseHeaderValue(LResponse, 'Allow'));

  LResponse := Send('GET', '/api/v1/statistics/extra', '');
  AssertErrorResponse(LResponse, 404, 'NOT_FOUND');

  FRepository.FailOnStatistics := True;
  LResponse := Send('GET', '/api/v1/statistics', '');
  AssertErrorResponse(LResponse, 503, 'DATABASE_UNAVAILABLE');
  FRepository.FailOnStatistics := False;
  LResponse := Send('GET', '/api/v1/statistics', '');
  Assert.AreEqual(200, LResponse.StatusCode);
end;

procedure TTaskApiControllerTests.ApiKeyIsEnforcedWhenConfigured;
var
  LController: TTaskApiController;
  LResponse: THttpResponse;
begin
  LController := TTaskApiController.Create(FService, 'unit-test-secret');
  try
    LResponse := LController.Handle(MakeRequest('GET', '/api/v1/tasks'));
    AssertErrorResponse(LResponse, 401, 'UNAUTHORIZED');
    Assert.IsFalse(Pos('unit-test-secret', LResponse.Body) > 0);

    LResponse := LController.Handle(
      MakeRequest('GET', '/api/v1/tasks', '', 'application/json', 'wrong'));
    AssertErrorResponse(LResponse, 401, 'UNAUTHORIZED');

    LResponse := LController.Handle(
      MakeRequest('GET', '/api/v1/tasks', '', 'application/json',
        'unit-test-secret'));
    Assert.AreEqual(200, LResponse.StatusCode);

    LResponse := LController.Handle(MakeRequest('GET', '/api/v1/statistics'));
    AssertErrorResponse(LResponse, 401, 'UNAUTHORIZED');
    LResponse := LController.Handle(
      MakeRequest('GET', '/api/v1/statistics', '', 'application/json',
        'unit-test-secret'));
    Assert.AreEqual(200, LResponse.StatusCode);

    LResponse := LController.Handle(
      MakeRequest('POST', '/api/v1/tasks', '{"title":"Authorized","priority":1}',
        'application/json', 'unit-test-secret'));
    Assert.AreEqual(201, LResponse.StatusCode);
    Assert.AreEqual(1, Length(FService.ListTasks));
  finally
    LController.Free;
  end;
end;

procedure TTaskApiControllerTests.StorageFailureMapsTo503WithoutFalseSuccess;
var
  LResponse: THttpResponse;
  LTask: TTask;
begin
  FRepository.FailOnInsert := True;
  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"Not saved","priority":1}');
  AssertErrorResponse(LResponse, 503, 'DATABASE_UNAVAILABLE');
  FRepository.FailOnInsert := False;
  Assert.AreEqual(0, Length(FService.ListTasks));

  LTask := FRepository.Seed('Existing', 2);

  FRepository.FailOnUpdate := True;
  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', '{"status":"COMPLETED"}');
  AssertErrorResponse(LResponse, 503, 'DATABASE_UNAVAILABLE');
  FRepository.FailOnUpdate := False;
  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual('PENDING', TaskField(LResponse, 'status'));
  Assert.IsTrue(TaskField(LResponse, 'completedAt') = '');

  FRepository.FailOnDelete := True;
  LResponse := Send('DELETE', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  AssertErrorResponse(LResponse, 503, 'DATABASE_UNAVAILABLE');
  FRepository.FailOnDelete := False;
  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual(200, LResponse.StatusCode);

  FRepository.FailOnList := True;
  LResponse := Send('GET', '/api/v1/tasks', '');
  AssertErrorResponse(LResponse, 503, 'DATABASE_UNAVAILABLE');
  FRepository.FailOnList := False;
end;

procedure TTaskApiControllerTests.UnexpectedFailureMapsTo500WithoutLeakingInternalDetails;
var
  LResponse: THttpResponse;
begin
  FRepository.RaiseUnexpectedOnList := True;
  LResponse := Send('GET', '/api/v1/tasks', '');
  AssertErrorResponse(LResponse, 500, 'INTERNAL_ERROR');
  Assert.IsFalse(Pos('Simulated unexpected failure', LResponse.Body) > 0);
  Assert.IsFalse(Pos('Exception', LResponse.Body) > 0);
end;

procedure TTaskApiControllerTests.DeeplyNestedJsonIsRejectedWithoutBreakingService;
var
  LResponse: THttpResponse;
  LTask: TTask;
  LDeep: string;
begin
  LTask := FRepository.Seed('Still available', 1);
  // Exactly the maximum accepted body size, but 32768 nested arrays.
  LDeep := StringOfChar('[', 32768) + StringOfChar(']', 32768);

  LResponse := Send('POST', '/api/v1/tasks', LDeep);
  AssertValidationError(LResponse, 'body');

  LResponse := Send('PATCH', '/api/v1/tasks/' + IntToStr(LTask.Id) +
    '/status', LDeep);
  AssertValidationError(LResponse, 'body');

  // Malformed deep nesting (no closing brackets) is rejected before parser.
  LResponse := Send('POST', '/api/v1/tasks', StringOfChar('[', 65536));
  AssertValidationError(LResponse, 'body');

  // Service/controller remain healthy and data unchanged.
  LResponse := Send('GET', '/api/v1/tasks/' + IntToStr(LTask.Id), '');
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual('PENDING', TaskField(LResponse, 'status'));
end;

procedure TTaskApiControllerTests.BracketsInsideStringsDoNotTriggerDepthLimit;
var
  LResponse: THttpResponse;
  LTitle: string;
begin
  LTitle := StringOfChar('[', TASK_TITLE_MAX_LENGTH);
  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":' + JsonQuote(LTitle) + ',"priority":1}');
  Assert.AreEqual(201, LResponse.StatusCode);
  Assert.AreEqual(LTitle, TaskField(LResponse, 'title'));

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"a\"[[[{{","priority":2}');
  Assert.AreEqual(201, LResponse.StatusCode);
  Assert.AreEqual('a"[[[{{', TaskField(LResponse, 'title'));

  LResponse := Send('POST', '/api/v1/tasks',
    '{"title":"a\\[[[{{","priority":3}');
  Assert.AreEqual(201, LResponse.StatusCode);
  Assert.AreEqual('a\[[[{{', TaskField(LResponse, 'title'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTaskApiControllerTests);

end.
