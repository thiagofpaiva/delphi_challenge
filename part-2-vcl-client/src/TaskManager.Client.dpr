program TaskManager.Client;

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Forms,
  Vcl.Dialogs,
  TaskManager.Client.Config,
  TaskManager.Client.Ports,
  TaskManager.Client.HttpTransport,
  TaskManager.Client.TaskApiClient,
  TaskManager.Client.AsyncExecutor,
  TaskManager.Client.MainForm;

var
  LSettings: TClientSettings;
  LTransport: IHttpTransport;
  LTaskApi: ITaskApi;
  LExecutor: IAsyncExecutor;
  LMainForm: TTaskListForm;
begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  try
    try
      LSettings := LoadClientSettingsFromEnvironment;
    except
      on E: EClientConfigurationException do
      begin
        MessageDlg('Configura' + #231 + #227 + 'o inv' + #225 + 'lida do cliente:' +
          sLineBreak + E.Message, mtError, [mbOK], 0);
        ExitCode := 1;
        Exit;
      end;
    end;

    LTransport := THttpTransport.Create(LSettings);
    LTaskApi := TTaskApiClient.Create(LTransport);
    LExecutor := TVclAsyncExecutor.Create;
    Application.CreateForm(TTaskListForm, LMainForm);
    LMainForm.Initialize(LTaskApi, LExecutor, LSettings.BaseUrl,
      LSettings.IsApiKeyConfigured);
    Application.Run;
  except
    on E: Exception do
    begin
      MessageDlg('Falha ao iniciar o aplicativo: ' + E.Message, mtError,
        [mbOK], 0);
      ExitCode := 1;
    end;
  end;
end.
