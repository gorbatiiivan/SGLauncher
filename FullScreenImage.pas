unit FullScreenImage;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.StdCtrls;

type
  TFullScreenForm = class(TForm)
    FullScreenImage: TImage;
    Label1: TLabel;
    Label2: TLabel;
    InformationBox: TScrollBox;
    NoteLabel: TLabel;
    InfoPanel: TPanel;
    DeveloperLabel: TLabel;
    PublisherLabel: TLabel;
    GenreLabel: TLabel;
    SeriesLabel: TLabel;
    PlatformLabel: TLabel;
    ReleaseLabel: TLabel;
    PlayModeLabel: TLabel;
    procedure FormMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormMouseWheel(Sender: TObject; Shift: TShiftState;
      WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure FormResize(Sender: TObject);
    procedure NoteLabelMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure NoteLabelMouseMove(Sender: TObject; Shift: TShiftState; X,
      Y: Integer);
    procedure NoteLabelMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
    FNoteDragging: Boolean;
    FNoteDragStartY: Integer;    // экранная Y курсора в момент нажатия
    FNoteDragStartPos: Integer;  // VertScrollBar.Position в момент нажатия
    FNoteMoved: Boolean;         // было ли реальное перемещение при зажатой кнопке
  public
    { Public declarations }
  end;

var
  FullScreenForm: TFullScreenForm;

implementation

{$R *.dfm}

uses Unit1, GamesCore;

procedure TFullScreenForm.FormCreate(Sender: TObject);
begin
  FullScreenImage.OnMouseUp := FormMouseUp;
  Label1.OnMouseUp          := FormMouseUp;
  Label2.OnMouseUp          := FormMouseUp;
  InformationBox.OnMouseUp  := FormMouseUp;
  InfoPanel.OnMouseUp       := FormMouseUp;
  DeveloperLabel.OnMouseUp  := FormMouseUp;
  PublisherLabel.OnMouseUp  := FormMouseUp;
  GenreLabel.OnMouseUp      := FormMouseUp;
  SeriesLabel.OnMouseUp     := FormMouseUp;
  PlatformLabel.OnMouseUp   := FormMouseUp;
  ReleaseLabel.OnMouseUp    := FormMouseUp;
  PlayModeLabel.OnMouseUp   := FormMouseUp;
end;

procedure TFullScreenForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var
  idx: Integer;
begin
  // 1. Главная форма жива и список не пустой
  if (SGLMainForm = nil) or (SGLMainForm.ListView1.Items.Count = 0) then
  begin
    Key := 0;
    Exit;
  end;

  // 2. Текущий индекс
  idx := SGLMainForm.ListView1.ItemIndex;
  if idx < 0 then idx := 0;

  // 3. Обработка клавиш
  case Key of
    VK_UP:
      begin
        // 3.1. Уже на первом элементе — ничего не делаем
       if idx = 0 then
       begin
        Key := 0;
        Exit;
       end;
       Dec(idx);
       SGLMainForm.ListView1.ItemIndex := idx;
       SGLMainForm.ListView1.Items[idx].MakeVisible(False);
       FullScreenImage.Picture := nil;
       SGLMainForm.UpdateFullScreenInfo;
      end;

    VK_DOWN:
      begin
        // 3.2. Уже на последнем элементе — ничего не делаем
       if idx >= SGLMainForm.ListView1.Items.Count - 1 then
       begin
        Key := 0;
        Exit;
       end;
       Inc(idx);
       SGLMainForm.ListView1.ItemIndex := idx;
       SGLMainForm.ListView1.Items[idx].MakeVisible(False);
       FullScreenImage.Picture := nil;
       SGLMainForm.UpdateFullScreenInfo;
      end;

    VK_LEFT:
      begin
        // 3.3. Предыдущий скриншот (грузится синхронно)
        SGLMainForm.PrevImgBtnClick(Sender);
        FullScreenImage.Picture.Assign(SGLMainForm.ScreenShotImage.Picture);
        Label2.Caption := SGLMainForm.GetImageInfoText;
      end;

    VK_RIGHT:
      begin
        // 3.4. Следующий скриншот (грузится синхронно)
        SGLMainForm.NextImgBtnClick(Sender);
        FullScreenImage.Picture.Assign(SGLMainForm.ScreenShotImage.Picture);
        Label2.Caption := SGLMainForm.GetImageInfoText;
      end;

    VK_RETURN:
      begin
        // 3.5. Запуск игры и закрытие; дальше ничего не применяем
        SGLMainForm.ListView1DblClick(Sender);
        Key := 0;
        Close;
        Exit;
      end;

    VK_ESCAPE:
      begin
        // 3.6. Закрытие
        Key := 0;
        Close;
        Exit;
      end;

  else
    Exit;  // остальные клавиши не трогаем
  end;

  // 4. Глотаем клавишу
  Key := 0;
end;

procedure TFullScreenForm.FormMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  // 1. Главная форма должна быть жива
  if SGLMainForm = nil then Exit;

  case Button of
    mbLeft:
      begin
        // 2. Следующий скриншот
        SGLMainForm.NextImgBtnClick(Sender);

        // 3. Копия картинки (Assign, а не WICImage: в Picture может лежать TBitmap)
        FullScreenImage.Picture.Assign(SGLMainForm.ScreenShotImage.Picture);

        // 4. Обновляем подпись "Image N / M"
        Label2.Caption := SGLMainForm.GetImageInfoText;
      end;

    mbRight, mbMiddle:
      // 5. Закрытие
      Close;
  end;
end;

procedure TFullScreenForm.FormMouseWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  // 1. Главная форма жива и есть что листать
  if (SGLMainForm = nil) or (SGLMainForm.ListView1.Items.Count = 0) then
    Exit;

  // 2. Колесо вверх — предыдущее, вниз — следующее
  if WheelDelta > 0 then
    SGLMainForm.PrevImgBtnClick(Sender)
  else
    SGLMainForm.NextImgBtnClick(Sender);

  // 3. Копия изображения и обновление подписи
  FullScreenImage.Picture.Assign(SGLMainForm.ScreenShotImage.Picture);
  Label2.Caption := SGLMainForm.GetImageInfoText;

  // 4. Событие обработано
  Handled := True;
end;

procedure TFullScreenForm.FormResize(Sender: TObject);
begin
  InformationBox.Width := Width div 4;
end;

procedure TFullScreenForm.NoteLabelMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  // 1. Только левая кнопка
  if Button <> mbLeft then Exit;

  // 2. Запоминаем старт (экранные координаты, т.к. Y метки "уезжает" при скролле)
  FNoteDragging     := True;
  FNoteDragStartY   := Mouse.CursorPos.Y;
  FNoteDragStartPos := InformationBox.VertScrollBar.Position;

  FNoteMoved := False;
end;

procedure TFullScreenForm.NoteLabelMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
begin
  // 1. Тянем только при зажатой кнопке
  if not FNoteDragging then Exit;

  // 1.1. Порог 3 px — меньше считаем кликом
  if Abs(Mouse.CursorPos.Y - FNoteDragStartY) > 3 then
    FNoteMoved := True;

  // 2. Текст следует за курсором (VCL сам ограничивает Position диапазоном)
  InformationBox.VertScrollBar.Position :=
    FNoteDragStartPos - (Mouse.CursorPos.Y - FNoteDragStartY);
end;

procedure TFullScreenForm.NoteLabelMouseUp(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  // 1. Конец перетаскивания
  if Button = mbLeft then
    FNoteDragging := False;

  // 2. Не было перетаскивания — обычный клик, отдаём форме
  //    (Close внутри — поэтому это последняя строка процедуры)
  if not FNoteMoved then
    FormMouseUp(Sender, Button, Shift, X, Y);
end;

end.
