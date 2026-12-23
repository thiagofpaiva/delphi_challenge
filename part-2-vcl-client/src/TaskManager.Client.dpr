program TaskManager.Client;

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Forms,
  Vcl.Dialogs,
  TaskManager.Client.Config in 'Infrastructure\TaskManager.Client.Config.pas',
  TaskManager.Client.Ports in 'Application\TaskManager.Client.Ports.pas',
  TaskManager.Client.HttpTransport in 'Infrastructure\TaskManager.Client.HttpTransport.pas',
  TaskManager.Client.TaskApiClient in 'Infrastructure\TaskManager.Client.TaskApiClient.pas',
  TaskManager.Client.ApiFactory in 'Infrastructure\TaskManager.Client.ApiFactory.pas',
  TaskManager.Client.AsyncExecutor in 'Infrastructure\TaskManager.Client.AsyncExecutor.pas',
  TaskManager.Client.MainForm in 'UI\TaskManager.Client.MainForm.pas',
  TaskManager.Client.Types in 'Domain\TaskManager.Client.Types.pas',
  TaskManager.Client.Validation in 'Application\TaskManager.Client.Validation.pas',
  TaskManager.Client.Views in 'Application\TaskManager.Client.Views.pas',
  TaskManager.Client.StatisticsDisplay in 'Application\TaskManager.Client.StatisticsDisplay.pas',
  TaskManager.Client.ErrorMessages in 'Application\TaskManager.Client.ErrorMessages.pas',
  TaskManager.Client.TaskListPresenter in 'Application\TaskManager.Client.TaskListPresenter.pas',
  TaskManager.Client.TaskEntryPresenter in 'Application\TaskManager.Client.TaskEntryPresenter.pas',
  TaskManager.Client.TaskStatisticsPresenter in 'Application\TaskManager.Client.TaskStatisticsPresenter.pas',
  TaskManager.Client.Ui.Controls in 'UI\TaskManager.Client.Ui.Controls.pas',
  TaskManager.Client.TaskEntryForm in 'UI\TaskManager.Client.TaskEntryForm.pas',
  TaskManager.Client.TaskStatisticsForm in 'UI\TaskManager.Client.TaskStatisticsForm.pas',
  TaskManager.Client.ConfirmForm in 'UI\TaskManager.Client.ConfirmForm.pas';

var
  LSettings: TClientSettings;
  LFactory: ITaskApiFactory;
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

    LFactory := TTaskApiFactory.New;
    LTaskApi := LFactory.CreateTaskApiFromSettings(LSettings);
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
