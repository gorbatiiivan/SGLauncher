unit GamesCore;

interface

uses
  Unit1, SystemUtils, FullScreenImage, Winapi.Windows, Winapi.Messages, System.SysUtils,
  System.Types, System.IOUtils, Vcl.Graphics, Vcl.Controls, Vcl.Forms, System.Classes,
  Vcl.Dialogs, Vcl.ComCtrls, Vcl.ExtCtrls, Vcl.ImgList, SyncObjs, PsAPI,
  Vcl.Imaging.jpeg, Vcl.Imaging.pngimage, Vcl.Imaging.GIFImg, Vcl.TabView,
  Math, ActiveX, ShellAPI, Vcl.Menus, ShlObj, StrUtils,  Winapi.CommCtrl,
  System.Generics.Collections, System.Generics.Defaults, Winapi.Wincodec;

type
  TSGLMainFormHelper = class helper for TSGLMainForm
    procedure CanvasTextShadowBorder(Canvas: TCanvas; const Text: string; R: TRect;
       Flags: UINT; ShadowColor: TColor = clBlack; Width: Integer = 1);
    function IsGameInstalled(const G: TGameData; LanguagesPack: TStringList = nil): Boolean;
    procedure AddGameToArray(const G: TGameData);
    procedure SortGameData;
    procedure ScanXMLFromDir(const Dir: string);
    procedure LoadXMLToArrayThreadSafe(const XMLFileName: string);
    procedure LoadXMLFilesMultiThreaded(const XMLFiles: TStringDynArray);
    procedure RefreshInstalledStatus;
    procedure ApplyFilters;
    procedure BuildGenreSeriesList(const PlatformFilter: string; Target: TStringList);
    procedure FillGenreSeriesCombo(const PlatformFilter: string);
    procedure FillFilterValues;
    procedure InitializePlatformTabs;
    procedure FinalizeLoading(ADeleteCache: Boolean = False);
    procedure UpdateLanguagesPackFromGames;
    procedure UpdateExtrasMenu(const GameIndex: Integer);
    procedure ClearGameInfo;
    procedure UpdateGenreSeriesComboForCurrentPlatform;
    procedure ShowGameByIndex(const ItemIndex: Integer);
    procedure UpdateFullScreenInfo;
    procedure UpdateMenuItemsForCurrentGame;
    procedure LoadImageWithRetry(const FileName: string;
              Image: TImage; MaxRetries: Integer = 1);
    procedure StartImageLoadThread(ItemIndex, RealIndex: Integer);
    procedure FindGameImages(const Platforms, GameName, ReleaseDate, ID,
              ForcedName: string; ImageList: TStringList);
    function GetPlatformImageFiles(const Platform: string): TStringDynArray;
    procedure DoProcessPendingTabChange(Sender: TObject);
    procedure PerformTabChange(NewTabIndex: Integer);
    procedure SetupListViewColumns;
    procedure AutoSizeListViewColumns;
    procedure SelectionTimerTimer(Sender: TObject);
    // Кэш распарсенных LanguagesPack по платформам
    function GetLanguagesPack(const Platform: string): TStringList;
    //Для миниатюр
    procedure CreateThumbnails;
    procedure ThumbnailClick(Sender: TObject);
    procedure HighlightSelected(APanel: TPanel);
    procedure StartThumbnailLoadThread;
    procedure ThumbnailLoadThreadProc;
    procedure CreateThumbnailSafe(const FilePath: string; Index: Integer);
    procedure UpdateThumbnailsUI;
    procedure SyncThumbnailWithCurrentIndex;
	  procedure ShowFirstImageAsync;
    procedure LoadFullImageAsync(const FilePath: string);
    procedure SyncThumbnailSelection;
    procedure ResizeThumbnail(Pnl: TPanel; const FilePath: string);
    //Бинарный кэш для спискок игр
    function  IsCacheValid(const CacheFile, XMLDir: string): Boolean;
    procedure SaveGameCache(const CacheFile: string; const XMLFiles: TStringDynArray);
    function  LoadGameCache(const CacheFile: string): Boolean;
    // Для фильтра по платформам
    procedure RefreshPlatformFilterMenu;
    procedure PlatformFilterMenuClick(Sender: TObject);
    procedure LoadPlatformFilterSettings;
    // Избранные
    function IsFavorite(const GameID: string): Boolean;
    procedure ToggleFavorite(const GameID: string);
    procedure UpdateFavoritesMenuItem;
    procedure LoadFavoritesFromConfig;
    procedure RemoveFilteredIndexFromView(ItemIndex: Integer);
    // Загрузка торрентов
    function IsExoFirstFolder(const Path: string): Boolean;
    function GetExoFolderName(const FullPath: string; const Del: Char): string;
    function GetExoFolderNamewithYear(const FullPath: string; const Del: Char; const Year: string): string;
    procedure Aria2Download(Language: String);
    function GetZipPathForLanguage(const G: TGameData; const Language: string): string;
    function TorrentFileExists(const G: TGameData; const Language: string): Boolean;
    function IsGameFolderExists(const G: TGameData; const Language: string): Boolean;
    // Превью по наведению (Hot) в ListView
    procedure StartHoverLoadThread;
    procedure HoverLoadThreadProc;
    procedure RequestHoverImage(RealIndex: Integer);
    function  GetHoverQueuedID: string;
    procedure ProcessHoverRequest(RealIndex: Integer);
    function LoadScaledHoverBitmapWIC(const FilePath: string; MaxSideOverride: Integer = 0): TBitmap;
    function  LoadScaledHoverBitmap(const FilePath: string; MaxSideOverride: Integer = 0): TBitmap;
    procedure HoverDwellTimerTimer(Sender: TObject);
    // Запуск игры (обычный exe или через эмулятор)
    procedure LaunchGame(const RealIndex: Integer);
    // Загрузка эмуляторов из Data\Emulators.xml
    procedure LoadEmulatorsXML;
    // Миниатюры видимых элементов ListView
    function FindTileImage(const Platforms, GameName, ReleaseYear, ID, ForcedName: string): string;
    function GetTileBitmap(ItemIndex, RealIndex: Integer): TBitmap;
    procedure StartTileLoadThread;
    procedure TileLoadThreadProc;
    procedure ProcessTileRequest(const Req: TTileRequest; Gen: Integer);
    procedure TrimTileCache;
    procedure ClearTileCache;
    function GetVisibleTileCount: Integer;
  end;

implementation

uses Aria2Thread, XMLLiteCore;

function TabViewIndexOfCaption(ATabs: TTabViewTabs; const ACaption: string): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to ATabs.Count - 1 do
    if SameText(ATabs[i].Caption, ACaption) then
      Exit(i);
end;

function RatingToStars(Rating: Integer): string;
begin
  if Rating <= 0 then
    Exit('');
  Result := StringOfChar('☆', Rating);
end;

function RoundRating(const S: string): Integer;
var
  F: Double;
begin
  Result := 0;
  if Trim(S) = '' then Exit;
  if not TryStrToFloat(Trim(S), F, TFormatSettings.Invariant) then Exit;
  Result := Trunc(F + 0.5);   // 4.4→4, 4.5→5, 5.0→5
  if Result < 0 then Result := 0;
end;

// Вспомогательная процедура
procedure TSGLMainFormHelper.CanvasTextShadowBorder(Canvas: TCanvas; const Text: string; R: TRect;
  Flags: UINT; ShadowColor: TColor = clBlack; Width: Integer = 1);
var
  OldColor: TColor;
  OldStyle: TBrushStyle;
  dx, dy: Integer;
  SR: TRect;
begin
  OldColor := Canvas.Font.Color;
  OldStyle := Canvas.Brush.Style;
  Canvas.Brush.Style := bsClear;

  Canvas.Font.Color := ShadowColor;
  for dy := -Width to Width do
    for dx := -Width to Width do
      if (dx <> 0) or (dy <> 0) then
      begin
        SR := R;
        OffsetRect(SR, dx, dy);
        DrawText(Canvas.Handle, PChar(Text), Length(Text), SR, Flags);
      end;

  Canvas.Font.Color := OldColor;
  DrawText(Canvas.Handle, PChar(Text), Length(Text), R, Flags);

  Canvas.Brush.Style := OldStyle;
end;

// XML
//------------------------------------------------------------------------------
function NormalizeLaunchBoxPath(const RelPath: string;
  IgnoredFolders: TStringList; LanguagesPack: TStringList = nil): string;
var
  Parts: TArray<string>;
  CleanParts: TArray<string>;
  I, C: Integer;
  FolderName: string;
  FoundIgnored: Boolean;
  IgnoredFolderName: string;
  HasLanguages: Boolean;
begin
  Result := '';

  if Trim(RelPath) = '' then Exit;

  // === Быстрая проверка: если LanguagesPack пустой — сразу чистим только игнорируемые папки ===
  HasLanguages := Assigned(LanguagesPack) and (LanguagesPack.Count > 0) and
                  (Trim(LanguagesPack.DelimitedText) <> '');

  Parts := RelPath.Split(['\', '/']);
  SetLength(CleanParts, Length(Parts));
  C := 0;
  FoundIgnored := False;
  IgnoredFolderName := '';

  for I := 0 to High(Parts) do
  begin
    FolderName := Parts[I];
    if FolderName = '' then
    begin
      CleanParts[C] := FolderName;
      Inc(C);
      Continue;
    end;

    // Пропускаем игнорируемые папки (начинающиеся с !)
    if (Length(FolderName) > 0) and (FolderName[1] = '!') and
       (IgnoredFolders.IndexOf(FolderName) >= 0) then
    begin
      FoundIgnored := True;
      IgnoredFolderName := FolderName;
      Continue;
    end;

    CleanParts[C] := FolderName;
    Inc(C);
  end;

  SetLength(CleanParts, C);
  Result := string.Join(PathDelim, CleanParts);

  // Если нет языковых папок или не найдена игнорируемая папка — возвращаем очищенный путь
  if not (FoundIgnored and HasLanguages) then
    Exit;

  // === Только если есть и игнорируемая папка, и языковые варианты — ищем альтернативы ===
  for var LangIdx := 0 to LanguagesPack.Count - 1 do
  begin
    var LangFolder := Trim(LanguagesPack[LangIdx]);
    if LangFolder = '' then Continue;

    var AltParts: TArray<string>;
    SetLength(AltParts, 0);

    for I := 0 to High(Parts) do
    begin
      FolderName := Parts[I];
      if FolderName = IgnoredFolderName then
        AltParts := AltParts + [LangFolder]
      else if FolderName <> '' then
        AltParts := AltParts + [FolderName];
    end;

    var AltPath := string.Join(PathDelim, AltParts);
    var FullAltPath := TPath.GetFullPath(TPath.Combine(LaunchBoxDir, AltPath));

    if TFile.Exists(FullAltPath) or TDirectory.Exists(ExtractFileDir(FullAltPath)) then
    begin
      Result := AltPath;   // Нашли лучший вариант — используем его
      Exit;
    end;
  end;

  // Если ничего не нашли — оставляем основной очищенный путь
end;

function TSGLMainFormHelper.IsGameInstalled(const G: TGameData; LanguagesPack: TStringList = nil): Boolean;
var
  CleanRelPath, FullPath, FullDir: string;
  Paths: TArray<string>;
  I: Integer;
  ActiveLP: TStringList;
begin
  Result := False;
  if Trim(G.ApplicationPath) = '' then Exit;

  if Assigned(LanguagesPack) then
    ActiveLP := LanguagesPack
  else
    ActiveLP := GetLanguagesPack(G.Platforms);

  // NormalizeLaunchBoxPath корректно работает с nil (HasLanguages = False)
  CleanRelPath := NormalizeLaunchBoxPath(G.ApplicationPath, FIgnoredFolders, ActiveLP);
  if CleanRelPath = '' then Exit;

  Paths := CleanRelPath.Split(['|']);
  for I := 0 to High(Paths) do
  begin
    if Trim(Paths[I]) = '' then Continue;
    FullPath := TPath.GetFullPath(TPath.Combine(LaunchBoxDir, Paths[I]));
    FullDir  := ExtractFileDir(FullPath);
    if DirectoryExists(FullDir) or FileExists(FullPath) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure TSGLMainFormHelper.AddGameToArray(const G: TGameData);
var
  ExistingIndex: Integer;
begin
  if Trim(G.GameName) = '' then Exit;

  FGameDataLock.Enter;
  try
    if (G.ID <> '') and FGameDict.TryGetValue(G.ID, ExistingIndex) then
    begin
      // Обновляем существующую игру
      if G.ApplicationPath <> '' then FGameData[ExistingIndex].ApplicationPath := G.ApplicationPath;
      if G.Platforms <> '' then FGameData[ExistingIndex].Platforms := G.Platforms;
      if G.ReleaseYear > 0 then FGameData[ExistingIndex].ReleaseYear := G.ReleaseYear;
      if G.Developer <> '' then FGameData[ExistingIndex].Developer := G.Developer;
      if G.Publisher <> '' then FGameData[ExistingIndex].Publisher := G.Publisher;
      if G.Genre <> '' then FGameData[ExistingIndex].Genre := G.Genre;
      if G.Series <> '' then FGameData[ExistingIndex].Series := G.Series;
      if G.Notes <> '' then FGameData[ExistingIndex].Notes := G.Notes;
      if G.Manual <> '' then FGameData[ExistingIndex].Manual := G.Manual;
      if G.ConfigurationPath <> '' then FGameData[ExistingIndex].ConfigurationPath := G.ConfigurationPath;
      if G.CommandLine <> '' then FGameData[ExistingIndex].CommandLine := G.CommandLine;
      if G.PlayMode <> '' then FGameData[ExistingIndex].PlayMode := G.PlayMode;
      if G.ConfigurationCommandLine <> '' then FGameData[ExistingIndex].ConfigurationCommandLine := G.ConfigurationCommandLine;
      if G.Emulator <> '' then FGameData[ExistingIndex].Emulator := G.Emulator;
      if G.Favorite then FGameData[ExistingIndex].Favorite := True;
      if G.StarRating > 0 then FGameData[ExistingIndex].StarRating := G.StarRating;
      if G.Rating <> '' then FGameData[ExistingIndex].Rating := G.Rating;
      if G.MaxPlayers > 0 then FGameData[ExistingIndex].MaxPlayers := G.MaxPlayers;
    end
    else
    begin
      // Добавляем новую игру
      if FActualGameCount >= Length(FGameData) then
        SetLength(FGameData, Length(FGameData) * 2 + 512);

      FGameData[FActualGameCount] := G;
      if G.ID <> '' then
        FGameDict.Add(G.ID, FActualGameCount);
      Inc(FActualGameCount);
    end;
  finally
    FGameDataLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.UpdateExtrasMenu(const GameIndex: Integer);

  // Вспомогательная процедура сортировки
  procedure SortStringArray(var Arr: TStringDynArray);
  begin
    TArray.Sort<string>(Arr,
    TComparer<string>.Construct(
      function(const A, B: string): Integer
      begin
        Result := CompareText(ExtractFileName(A), ExtractFileName(B));
      end
    )
  );
  end;

  // Рекурсивная процедура добавления содержимого папки в меню
  procedure AddFolderToMenu(ParentMenu: TMenuItem; const FolderPath: string);
  var
    SubDirs   : TStringDynArray;
    Files     : TStringDynArray;
    SubDir    : string;
    FileName  : string;
    SubMenu   : TMenuItem;
    MenuItem  : TMenuItem;
    Icon      : TIcon;
    FileInfo  : TSHFileInfo;
  begin
    // Подпапки
    SubDirs := TDirectory.GetDirectories(FolderPath);
    SortStringArray(SubDirs);

    for SubDir in SubDirs do
    begin
      SubMenu := TMenuItem.Create(ParentMenu);
      SubMenu.Caption := ExtractFileName(SubDir);

      // иконка папки (если получится)
      if SHGetFileInfo(PChar(SubDir), 0, FileInfo, SizeOf(FileInfo),
                       SHGFI_ICON or SHGFI_LARGEICON or SHGFI_SYSICONINDEX) <> 0 then
      begin
        try
          Icon := TIcon.Create;
          try
            Icon.Handle := FileInfo.hIcon;
            SubMenu.ImageIndex := ListViewPopupActionBar.Images.AddIcon(Icon);
          finally
            DestroyIcon(FileInfo.hIcon);
            Icon.Free;
          end;
        except
          SubMenu.ImageIndex := -1;
        end;
      end
      else
        SubMenu.ImageIndex := -1;

      // рекурсия
      AddFolderToMenu(SubMenu, SubDir);

      // добавляем подпапку только если в ней что-то есть
      if SubMenu.Count > 0 then
        ParentMenu.Add(SubMenu)
      else
        SubMenu.Free;
    end;

    // Файлы в текущей папке
    Files := TDirectory.GetFiles(FolderPath, '*.*', TSearchOption.soTopDirectoryOnly);
    SortStringArray(Files);

    for FileName in Files do
    begin
      MenuItem := TMenuItem.Create(ParentMenu);
      MenuItem.Caption := ChangeFileExt(ExtractFileName(FileName), '');
      MenuItem.Hint    := FileName;
      MenuItem.OnClick := OnExtrasMenuItemClick;

      // иконка файла
      if SHGetFileInfo(PChar(FileName), 0, FileInfo, SizeOf(FileInfo),
                       SHGFI_ICON or SHGFI_LARGEICON or SHGFI_USEFILEATTRIBUTES) <> 0 then
      begin
        try
          Icon := TIcon.Create;
          try
            Icon.Handle := FileInfo.hIcon;
            MenuItem.ImageIndex := ListViewPopupActionBar.Images.AddIcon(Icon);
          finally
            DestroyIcon(FileInfo.hIcon);
            Icon.Free;
          end;
        except
          MenuItem.ImageIndex := -1;
        end;
      end
      else
        MenuItem.ImageIndex := -1;

      ParentMenu.Add(MenuItem);
    end;
  end;

  // Функция для преобразования названия папки в название меню
  function GetLanguageCaption(const LangFolder: string): string;
  var
    LangName: string;
  begin
   // Убираем только ведущий '!', если есть
   if (Length(LangFolder) > 0) and (LangFolder[1] = '!') then
     LangName := Copy(LangFolder, 2, MaxInt)
   else
     LangName := LangFolder;

   // Преобразуем первую букву в заглавную
   if Length(LangName) > 0 then
     LangName := UpperCase(LangName[1]) + Copy(LangName, 2, MaxInt);

   Result := LangName;
  end;

  // Процедура добавления языковых extras
  // Процедура добавления языковых extras
 procedure AddLanguageExtras(const BasePath, LangFolder: string);
 var
  LangMenu: TMenuItem;
  LangPath: string;
  RelativePath: string;
  GameFolder: string;
  PathWithoutGame: string;
  LangCaption: string;
 begin
  // Получаем название для меню
  LangCaption := GetLanguageCaption(LangFolder);

  // Получаем относительный путь (убираем последний слеш)
  RelativePath := ExcludeTrailingPathDelimiter(BasePath);

  // Находим папку игры (последний компонент пути)
  GameFolder := ExtractFileName(RelativePath);

  // Получаем путь без папки игры
  PathWithoutGame := ExcludeTrailingPathDelimiter(ExtractFilePath(RelativePath));

  // Строим новый путь - Обратите внимание: НЕ добавляем LaunchBoxDir повторно,
  // так как BasePath уже включает относительный путь от LaunchBoxDir
  LangPath := IncludeTrailingPathDelimiter(LaunchBoxDir) +
              PathWithoutGame + '\' + LangFolder + '\' +
              GameFolder + '\Extras';

  // Для отладки - показываем путь
  // ShowMessage(LangPath);

  // Проверяем существование
  if not TDirectory.Exists(LangPath) then
    Exit;

  LangMenu := TMenuItem.Create(ListViewPopupActionBar);
  LangMenu.Caption := LangCaption;

  AddFolderToMenu(LangMenu, LangPath);

  if LangMenu.Count > 0 then
    ListViewPopupActionBar.Items.Add(LangMenu)
  else
    LangMenu.Free;
 end;

  // Процедура для разделения строки с языками и добавления их
  procedure AddLanguagesFromString(const BasePath, LanguagesString: string);
  var
    Languages: TStringList;
    i: Integer;
  begin
    Languages := TStringList.Create;
    try
      // Разделяем строку по точке с запятой
      Languages.Delimiter := ';';
      Languages.StrictDelimiter := True;
      Languages.DelimitedText := LanguagesString;

      // Добавляем каждый язык
      for i := 0 to Languages.Count - 1 do
      begin
        if Trim(Languages[i]) <> '' then
          AddLanguageExtras(BasePath, Trim(Languages[i]));
      end;
    finally
      Languages.Free;
    end;
  end;

var
  AppPath, BasePath, FullExtrasPath, LanguagesString: string;
  Separator: TMenuItem;
  ExtrasMenu: TMenuItem;
  HasItems: Boolean;
  FixedMenuCount: Integer;
  MarkerIdx: Integer;
begin
  // Удаляем всё, что после маркера
  MarkerIdx := ListViewPopupActionBar.Items.IndexOf(sepDynamicStart);
  if MarkerIdx >= 0 then
    while ListViewPopupActionBar.Items.Count > MarkerIdx + 1 do
      ListViewPopupActionBar.Items.Delete(ListViewPopupActionBar.Items.Count - 1);

  if GameIndex = -1 then Exit;
  AppPath := FGameData[GameIndex].ApplicationPath;
  if AppPath = '' then Exit;

  BasePath := ExtractFilePath(AppPath);
  FullExtrasPath := IncludeTrailingPathDelimiter(LaunchBoxDir) +
                    IncludeTrailingPathDelimiter(BasePath) + 'Extras';

  // Проверяем, есть ли что-нибудь для добавления
  HasItems := TDirectory.Exists(FullExtrasPath);

  // Проверяем наличие языковых папок (можно добавить функцию для проверки)
  LanguagesString := FConfig.ReadString('LanguagesPack', FGameData[GameIndex].Platforms, '');

  // Если нет ни основной папки, ни языковых - выходим
  if not HasItems and (LanguagesString = '') then
    Exit;

  // разделитель перед дополнительными пунктами
  Separator := TMenuItem.Create(ListViewPopupActionBar);
  Separator.Caption := '-';
  ListViewPopupActionBar.Items.Add(Separator);

  // создаём ImageList если его ещё нет
  if not Assigned(ListViewPopupActionBar.Images) then
  begin
    ListViewPopupActionBar.Images := TImageList.Create(ListViewPopupActionBar);
    ListViewPopupActionBar.Images.ColorDepth := cd32Bit;
    ListViewPopupActionBar.Images.Width  := 16;
    ListViewPopupActionBar.Images.Height := 16;
  end;

  if Assigned(ListViewPopupActionBar.Images) then
  ListViewPopupActionBar.Images.Clear;

  // Добавляем основную папку Extras, если она существует
  if HasItems then
  begin
    ExtrasMenu := TMenuItem.Create(ListViewPopupActionBar);
    ExtrasMenu.Caption := 'English';

    // сразу добавляем содержимое Extras в основное меню
    AddFolderToMenu(ExtrasMenu, FullExtrasPath);

    // если папка не пустая - добавляем пункт
    if ExtrasMenu.Count > 0 then
      ListViewPopupActionBar.Items.Add(ExtrasMenu)
    else
      ExtrasMenu.Free;
  end;

  // Добавляем языковые папки (даже если основной папки нет)
  if LanguagesString <> '' then
    AddLanguagesFromString(BasePath, LanguagesString);
end;

procedure TSGLMainFormHelper.ClearGameInfo;
begin
  // Таймер для переключения игр
  FSelectionTimer.Enabled := False;
  FPendingItemIndex := -1;

  ListView1.ItemIndex := -1;
  TitleLabel.Caption := '';
  PlatformLabel.Caption := '';
  ReleaseLabel.Caption := '';
  DeveloperLabel.Caption := '';
  PublisherLabel.Caption := '';
  GenreLabel.Caption := '';
  SeriesLabel.Caption := '';
  PlayModeLabel.Caption := '';
  Label1.Caption := '';
  ResizeLabelToText(Label1);
  ScreenShotImage.Picture := nil;
  ImgCurIndex := -1;
  ImgList.Clear;
  NextImgBtn.Enabled := False;
  PrevImgBtn.Enabled := False;

  // очистить накопленные иконки
  while ListViewPopupActionBar.Items.Count > ListViewPopupActionBar.Items.IndexOf(sepDynamicStart) + 1 do
    ListViewPopupActionBar.Items.Delete(ListViewPopupActionBar.Items.Count - 1);
  if ListViewPopupActionBar.Images <> nil then
    (ListViewPopupActionBar.Images as TImageList).Clear;

  // очистка миниатюр
  FThumbnailCancel := True;
  // завершения потока загрузки миниатюр
  if Assigned(FThumbnailLoadThread) then
  begin
    FThumbnailLoadThread.Terminate;
    FThumbnailLoadThread.WaitFor;
    FreeAndNil(FThumbnailLoadThread);
  end;

  while FlowPanel1.ControlCount > 0 do
    FlowPanel1.Controls[0].Free;

  // Освобождаем все битмапы из кэша
  if Assigned(FHoverBitmap) then
    FHoverBitmap.SetSize(0, 0);
  FHoverBitmapID := '';
  FHoverQueuedID := '';

  FSelectedPanel := nil;
  FAllImageFiles := nil;
  FCurrentThumbnailIndex := 0;
  // Сбрасываем флаги потока
  FThumbnailPending := False;
  FThumbnailCancel := False;

  // Очистка кэша
  FHoverLock.Enter;
  try
    FHoverNotFoundCache.Clear;
  finally
    FHoverLock.Leave;
  end;
  //------------------------------------
end;

procedure TSGLMainFormHelper.BuildGenreSeriesList(const PlatformFilter: string;
  Target: TStringList);
var
  i, j: Integer;
  GameGenres, GameSeries, PlayModes: TStringDynArray;
  IsAll, IsInstalled: Boolean;
begin
  IsAll       := SameText(PlatformFilter, 'All');
  IsInstalled := SameText(PlatformFilter, 'Installed');

  for i := 0 to High(FGameData) do
  begin
    if IsInstalled then
    begin
      if not FGameData[i].IsInstalled then Continue;
    end
    else if not IsAll then
    begin
      if not SameText(FGameData[i].Platforms, PlatformFilter) then Continue;
    end;

    // === Жанры ===
    if FGameData[i].Genre <> '' then
    begin
      GameGenres := FGameData[i].Genre.Split([';'{, '/'}]);
      for j := 0 to High(GameGenres) do
      begin
        GameGenres[j] := Trim(GameGenres[j]);
        if GameGenres[j] <> '' then
          Target.Add('[Genre] ' + GameGenres[j]);
      end;
    end;

    // === Серии ===
    if FGameData[i].Series <> '' then
    begin
      GameSeries := FGameData[i].Series.Split([';'{, '/'}]);
      for j := 0 to High(GameSeries) do
      begin
        GameSeries[j] := Trim(GameSeries[j]);
        if GameSeries[j] <> '' then
          Target.Add('[Series] ' + GameSeries[j]);
      end;
    end;

    // === PlayMode ===
    if FGameData[i].PlayMode <> '' then
    begin
      PlayModes := FGameData[i].PlayMode.Split([';']);
      for j := 0 to High(PlayModes) do
      begin
        PlayModes[j] := Trim(PlayModes[j]);
        if PlayModes[j] <> '' then
          Target.Add('[PlayMode] ' + PlayModes[j]);
      end;
    end;

    // === Developer ===
    if FGameData[i].Developer <> '' then
      Target.Add('[Developer] ' + Trim(FGameData[i].Developer));

    // === Publisher ===
    if FGameData[i].Publisher <> '' then
      Target.Add('[Publisher] ' + Trim(FGameData[i].Publisher));

    // === Source ===
    if FGameData[i].Source <> '' then
     begin
      var Sources := FGameData[i].Source.Split([';']);
      for var s in Sources do
      if Trim(s) <> '' then
        Target.Add('[Source] ' + Trim(s));
     end;

    // === Year ===
    if FGameData[i].ReleaseYear > 0 then
      Target.Add('[Year] ' + IntToStr(FGameData[i].ReleaseYear));
  end;
end;

procedure TSGLMainFormHelper.FillGenreSeriesCombo(const PlatformFilter: string);
var
  SavedName: string;
  SavedIdx: Integer;
begin
  if ComboBox1.Items.Count = 0 then
  begin
    // Читаем по имени, а не по индексу — Sorted=True меняет порядок
    SavedName := FConfig.ReadString('SGAllSettings', 'LastFilterCategory', 'Genre');

    ComboBox1.Items.BeginUpdate;
    try
      ComboBox1.Clear;
      ComboBox1.Items.AddStrings(['Genre', 'Series', 'Developer', 'Publisher',
                                  'Play Mode', 'Source', 'Year', 'Favorite',
                                  'Star Rating', 'Rating', 'Max Players']);

      // С Sorted=True порядок уже алфавитный — индекс ищем по имени
      SavedIdx := ComboBox1.Items.IndexOf(SavedName);
      if SavedIdx < 0 then
        SavedIdx := ComboBox1.Items.IndexOf('Genre');  // дефолт по имени, а не «0»
      if SavedIdx < 0 then
        SavedIdx := 0;                                 // крайний случай

      ComboBox1.ItemIndex := SavedIdx;
    finally
      ComboBox1.Items.EndUpdate;
    end;
  end;

  FillFilterValues;
end;

procedure TSGLMainFormHelper.FillFilterValues;
var
  SL: TStringList;
  i: Integer;
  Parts: TStringDynArray;
  SelectedPlatform: string;
  IsAllTab, IsInstalledTab, IsFavoritesTab: Boolean;
  SelectedPlatforms: TStringList;
  PlatformFilterActive: Boolean;
  GamePlatforms: string;
  Category: string;
begin
  if TabView1.TabIndex < 0 then Exit;

  if ComboBox1.ItemIndex >= 0 then
    Category := ComboBox1.Items[ComboBox1.ItemIndex]
  else
    Category := '';

  SL := TStringList.Create;
  try
    SL.Sorted := True;
    SL.Duplicates := dupIgnore;

    // === Star Rating: значения фиксированы, цикл по играм не нужен ===
    if SameText(Category, 'Star Rating') then
    begin
      ComboBox2.Items.BeginUpdate;
      try
        ComboBox2.Clear;
        ComboBox2.Items.Add('All');
        for var Stars := 5 downto 1 do
          ComboBox2.Items.Add(RatingToStars(Stars));
        ComboBox2.ItemIndex := 0;
      finally
        ComboBox2.Items.EndUpdate;
      end;
      Exit;   // finally освободит SL
    end;

    SelectedPlatform := TabView1.Tabs[TabView1.TabIndex].Caption;
    IsAllTab := SameText(SelectedPlatform, 'All');
    IsInstalledTab := SameText(SelectedPlatform, 'Installed');
    IsFavoritesTab := SameText(SelectedPlatform, 'Favorites');

    // Определяем, какой список платформ использовать
    if IsAllTab then
    begin
      SelectedPlatforms := FSelectedPlatformsAll;
      PlatformFilterActive := FPlatformFilterActiveAll;
    end
    else if IsInstalledTab then
    begin
      SelectedPlatforms := FSelectedPlatformsInstalled;
      PlatformFilterActive := FPlatformFilterActiveInstalled;
    end
    else if IsFavoritesTab then
    begin
      SelectedPlatforms := FSelectedPlatformsFavorites;
      PlatformFilterActive := FPlatformFilterActiveFavorites;
    end
    else
    begin
      SelectedPlatforms := nil;
      PlatformFilterActive := False;
    end;

        // === Max Players: только реально существующие значения,
    //     с учётом текущей вкладки и платформенного фильтра ===
    if SameText(Category, 'Max Players') then
    begin
      var PlayersList := TList<Integer>.Create;
      try
        for i := 0 to High(FGameData) do
        begin
          if IsInstalledTab then
          begin
            if not FGameData[i].IsInstalled then Continue;
          end
          else if IsFavoritesTab then
          begin
            if not IsFavorite(FGameData[i].ID) then Continue;
          end
          else if not IsAllTab then
          begin
            if not SameText(FGameData[i].Platforms, SelectedPlatform) then Continue;
          end;

          if PlatformFilterActive and Assigned(SelectedPlatforms) then
          begin
            if (FGameData[i].Platforms <> '') and
               (SelectedPlatforms.IndexOf(FGameData[i].Platforms) < 0) then
              Continue;
          end;

          if FGameData[i].MaxPlayers > 0 then
            PlayersList.Add(FGameData[i].MaxPlayers);
        end;

        PlayersList.Sort;

        ComboBox2.Items.BeginUpdate;
        try
          ComboBox2.Clear;
          ComboBox2.Items.Add('All');

          var LastVal := -1;
          for var V in PlayersList do
            if V <> LastVal then
            begin
              ComboBox2.Items.Add(IntToStr(V));
              LastVal := V;
            end;

          ComboBox2.ItemIndex := 0;
        finally
          ComboBox2.Items.EndUpdate;
        end;
      finally
        PlayersList.Free;
      end;

      Exit;
    end;

    for i := 0 to High(FGameData) do
    begin
      // === Основной фильтр по вкладке ===
      if IsInstalledTab then
      begin
        if not FGameData[i].IsInstalled then Continue;
      end
      else if IsFavoritesTab then
      begin
        if not IsFavorite(FGameData[i].ID) then Continue;
      end
      else if not IsAllTab then
      begin
        if not SameText(FGameData[i].Platforms, SelectedPlatform) then Continue;
      end;

      // === Дополнительный фильтр по выбранным платформам (pmPlatformFilter) ===
      if PlatformFilterActive and Assigned(SelectedPlatforms) then
      begin
        GamePlatforms := FGameData[i].Platforms;
        if (GamePlatforms <> '') and (SelectedPlatforms.IndexOf(GamePlatforms) < 0) then
          Continue;
      end;

      if SameText(Category, 'Genre') then
        Parts := FGameData[i].Genre.Split([';'{,'/'}])
      else if SameText(Category, 'Series') then
        Parts := FGameData[i].Series.Split([';'{,'/'}])
      else if SameText(Category, 'Developer') then
        Parts := FGameData[i].Developer.Split([';'])
      else if SameText(Category, 'Publisher') then
        Parts := FGameData[i].Publisher.Split([';'])
      else if SameText(Category, 'Play Mode') then
        Parts := FGameData[i].PlayMode.Split([';'])
      else if SameText(Category, 'Source') then
        Parts := FGameData[i].Source.Split([';'])
      else if SameText(Category, 'Rating') then
        Parts := FGameData[i].Rating.Split([';'])
      else if SameText(Category, 'Year') then
      begin
        if FGameData[i].ReleaseYear > 0 then
          SL.Add(IntToStr(FGameData[i].ReleaseYear));
        Continue; // пропускаем Parts
      end
      else
        Continue;

      for var s in Parts do
        if Trim(s) <> '' then
          SL.Add(Trim(s));
    end;

    ComboBox2.Items.BeginUpdate;
    try
      ComboBox2.Clear;
      ComboBox2.Items.Add('All');

      if SameText(Category, 'Favorite') then
      begin
        // Favorite — фиксированные значения; SL в этом режиме пуст,
        // потому что case в цикле уходит в else Continue
        ComboBox2.Items.Add('Yes');
        ComboBox2.Items.Add('No');
      end
      else
        ComboBox2.Items.AddStrings(SL);

      ComboBox2.ItemIndex := 0;
    finally
      ComboBox2.Items.EndUpdate;
    end;
  finally
    SL.Free;
  end;
end;

procedure TSGLMainFormHelper.InitializePlatformTabs;
var
  i: Integer;
  Platforms: TStringList;
  LTab: TTabViewTab;
begin
  Platforms := TStringList.Create;
  try
    Platforms.Sorted     := True;
    Platforms.Duplicates := dupIgnore;

    for i := 0 to High(FGameData) do
      if (FGameData[i].Platforms <> '') and
         (FGameData[i].Platforms <> 'All') and
         (FGameData[i].Platforms <> 'Installed') and
         (FGameData[i].Platforms <> 'Favorites') then
        Platforms.Add(FGameData[i].Platforms);

    TabView1.Tabs.Clear;
    LTab := TTabViewTab(TabView1.Tabs.Add);
    LTab.Caption := 'All';
    LTab := TTabViewTab(TabView1.Tabs.Add);
    LTab.Caption := 'Installed';
    LTab := TTabViewTab(TabView1.Tabs.Add);
    LTab.Caption := 'Favorites';
    for i := 0 to Platforms.Count - 1 do
    begin
      LTab := TTabViewTab(TabView1.Tabs.Add);
      LTab.Caption := Platforms[i];
    end;

  finally
    Platforms.Free;
  end;

  // === ЗЕРКАЛО: перестраиваем NavigationView1 под только что созданные вкладки ===
  SyncNavigationViewFromTabView;
end;

procedure TSGLMainFormHelper.FinalizeLoading(ADeleteCache: Boolean = False);
var
  PlatformsDir: string;
  CacheFile: string;
  XMLFiles: TStringDynArray;
  SavedTab: string;
  TabIdx: Integer;
begin
  PlatformsDir := LaunchBoxDir + '\Data\Platforms\';

  // 1. При вызове через F5/меню — защита от двойного вызова
  if ADeleteCache then
  begin
    if FClosing or (csDestroying in ComponentState) or not FLoadingComplete then Exit;
    if Assigned(FLoaderThread) and not FLoaderThread.Finished then Exit;
  end;

  // 2. При старте — проверяем наличие папки и XML
  if not ADeleteCache then
  begin
    if not TDirectory.Exists(PlatformsDir) then
    begin
      TrayIcon.Icon := Application.Icon;
      SGLMainForm.Icon := Application.Icon;
      Caption := 'Folder not found';
      TrayIcon.Hint := Caption;
      Exit;
    end;

    XMLFiles := TDirectory.GetFiles(PlatformsDir, '*.xml', TSearchOption.soTopDirectoryOnly);
    if Length(XMLFiles) = 0 then
    begin
      TrayIcon.Icon := Application.Icon;
      SGLMainForm.Icon := Application.Icon;
      Caption := 'No XML files';
      TrayIcon.Hint := Caption;
      Exit;
    end;
  end;

  // 3. Общая подготовка UI
  FClosing := False;
  FLoadingComplete := False;
  UseBinaryCacheMenuItem.Enabled := False;

  if ADeleteCache then
  begin
    // 4a. Режим пересоздания кэша (F5 / меню)
    ClearGameInfo;
    ListView1.Items.Count := 0;
    Caption := 'Refreshing database...';

    // 5. Удаляем .bin чтобы ScanXMLFromDir пересоздал его
    CacheFile := ExtractFilePath(ParamStr(0)) + ExtractFileName(ChangeFileExt(ParamStr(0), '.bin'));
    if FileExists(CacheFile) then
      try
        TFile.Delete(CacheFile);
      except
        // ignore
      end;
  end
  else
  begin
    // 4b. Режим первого запуска
    Caption := 'Loading...';
  end;

  TrayIcon.Hint := Caption;

  // 6. Запускаем поток загрузки
  FLoaderThread := TThread.CreateAnonymousThread(
    procedure
    begin
      CoInitialize(nil);
      try
        ScanXMLFromDir(PlatformsDir);
        SetLength(FGameData, FActualGameCount);

        if TThread.CurrentThread.CheckTerminated or FClosing then Exit;

        // 7. Восстанавливаем UI в главном потоке
        TThread.Queue(nil,
          procedure
          begin
            if FClosing or (csDestroying in ComponentState) then Exit;

            Edit1.Enabled := True;
            ComboBox1.Enabled := True;
            ComboBox2.Enabled := True;
            TrackBar1.Enabled := True;
            PlatformBtn.Enabled := True;
            ScrollBox1.Enabled := True;
            NextImgBtn.Enabled := True;
            UseBinaryCacheMenuItem.Enabled := True;
            TrayIcon.Icon := Application.Icon;
            SGLMainForm.Icon := Application.Icon;

            InitializePlatformTabs;
            FLoadingComplete := True;
            UpdateLanguagesPackFromGames;

            SavedTab := FConfig.ReadString('SGAllSettings', 'LastTab', 'All');
            TabIdx := TabViewIndexOfCaption(TabView1.Tabs, SavedTab);
            if TabIdx < 0 then TabIdx := TabViewIndexOfCaption(TabView1.Tabs, 'All');
            if TabIdx < 0 then TabIdx := 0;
            TabView1.TabIndex := TabIdx;
            SyncNavViewSelection;
            TabView1.Invalidate;
            TabView1.Update;

            SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(False), 0);
            try
              SetupListViewColumns;
              UpdateGenreSeriesComboForCurrentPlatform;
              ApplyFilters;
              TabView1.TabIndex := TabIdx;
              ListView1.Items.Count := Length(FFilteredIndices);
              AutoSizeListViewColumns;
            finally
              SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(True), 0);
              RedrawWindow(ListView1.Handle, nil, 0,
                RDW_ERASE or RDW_FRAME or RDW_INVALIDATE or RDW_ALLCHILDREN);
              TabView1.Invalidate;
              TabView1.Update;
            end;

            if FConfig.ReadBool('SGAllSettings', 'EmptyWorkingSet', False) then
              if Win32Platform = VER_PLATFORM_WIN32_NT then
              begin
                EmptyWorkingSet(GetCurrentProcess);
                SetProcessWorkingSetSize(GetCurrentProcess, SIZE_T(-1), SIZE_T(-1));
              end;

            Caption := Format('%s %d', [TabView1.Tabs[TabView1.TabIndex].Caption + ' - ', Length(FFilteredIndices)]);
            if Length(FGameData) <> Length(FFilteredIndices) then
              Caption := Caption + Format(' / %d', [Length(FGameData)]);
            TrayIcon.Hint := Caption;

            ActiveControl := ListView1;
            if ListView1.Items.Count > 0 then
            begin
              ListView1.ItemIndex := 0;
              ListView1.Selected := ListView1.Items[0];
              ListView1.Selected.MakeVisible(False);
            end;
          end);
      finally
        CoUninitialize;
      end;
    end
  );

  FLoaderThread.FreeOnTerminate := False;
  FLoaderThread.Start;
end;

procedure TSGLMainFormHelper.UpdateLanguagesPackFromGames;
var
  i: Integer;
  Platform: string;
  SL: TStringList;
begin
  if not Assigned(FConfig) then Exit;

  SL := TStringList.Create;
  try
    SL.Sorted := True;
    SL.Duplicates := dupIgnore;

    // Собираем уникальные платформы из всех игр
    for i := 0 to High(FGameData) do
    begin
      Platform := Trim(FGameData[i].Platforms);
      if Platform = '' then Continue;
      // Исключаем служебные значения, которые не являются реальными платформами
      if SameText(Platform, 'All') or SameText(Platform, 'Installed') or SameText(Platform, 'Favorites') then
        Continue;
      SL.Add(Platform);
    end;

    // Добавляем недостающие платформы в секцию LanguagesPack с пустым значением
    for i := 0 to SL.Count - 1 do
    begin
      Platform := SL[i];
      if not FConfig.ValueExists('LanguagesPack', Platform) then
        FConfig.WriteString('LanguagesPack', Platform, '');
    end;

    FConfig.UpdateFile;
  finally
    SL.Free;
  end;
end;

procedure TSGLMainFormHelper.ApplyFilters;
var
  i, Count: Integer;
  SelectedPlatform: string;
  FilterValue: string;
  Match: Boolean;
  IsPlatformTab: Boolean;
  SelectedPlatforms: TStringList;
  PlatformFilterActive: Boolean;
  Category: string;
begin
  if not FLoadingComplete then Exit;

  if ComboBox1.ItemIndex >= 0 then
    Category := ComboBox1.Items[ComboBox1.ItemIndex]
  else
    Category := '';

  SelectedPlatform := TabView1.Tabs[TabView1.TabIndex].Caption;
  Count := 0;
  SetLength(FFilteredIndices, Length(FGameData));

  // Определяем, является ли текущая вкладка конкретной платформой
  IsPlatformTab := not (SameText(SelectedPlatform, 'All') or
                        SameText(SelectedPlatform, 'Installed') or
                        SameText(SelectedPlatform, 'Favorites'));

  // Выбираем правильные настройки фильтра
  if SameText(SelectedPlatform, 'All') then
  begin
    SelectedPlatforms := FSelectedPlatformsAll;
    PlatformFilterActive := FPlatformFilterActiveAll;
  end
  else if SameText(SelectedPlatform, 'Installed') then
  begin
    SelectedPlatforms := FSelectedPlatformsInstalled;
    PlatformFilterActive := FPlatformFilterActiveInstalled;
  end
  else if SameText(SelectedPlatform, 'Favorites') then
  begin
    SelectedPlatforms := FSelectedPlatformsFavorites;
    PlatformFilterActive := FPlatformFilterActiveFavorites;
  end
  else
  begin
    SelectedPlatforms := nil;
    PlatformFilterActive := False;
  end;

  for i := 0 to High(FGameData) do
  begin
    // Фильтр по платформе / Installed
    if SameText(SelectedPlatform, 'Installed') then
    begin
      if not FGameData[i].IsInstalled then Continue;
    end
    else if SameText(SelectedPlatform, 'Favorites') then
    begin
      if not IsFavorite(FGameData[i].ID) then Continue;
    end
    else if (SelectedPlatform <> 'All') and
            not SameText(FGameData[i].Platforms, SelectedPlatform) then
      Continue;

        // ==================== ФИЛЬТР ПО ВЫБРАННЫМ ПЛАТФОРМАМ (pmPlatformFilter) ====================
    // Применяем ТОЛЬКО на вкладках "All" и "Installed"
    if not IsPlatformTab and PlatformFilterActive and Assigned(SelectedPlatforms) then
    begin
      if SelectedPlatforms.IndexOf(FGameData[i].Platforms) < 0 then
        Continue;
    end;

    // ==================== ФИЛЬТР ПО ComboBox2 ====================
    if (ComboBox2.ItemIndex > 0) and (ComboBox2.Text <> 'All') then
    begin
      Match := False;
      FilterValue := Trim(ComboBox2.Text);

      if SameText(Category, 'Genre') then
      begin
        if FGameData[i].Genre <> '' then
          for var g in FGameData[i].Genre.Split([';'{,'/'}]) do
            if SameText(Trim(g), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Series') then
      begin
        if FGameData[i].Series <> '' then
          for var s in FGameData[i].Series.Split([';'{,'/'}]) do
            if SameText(Trim(s), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Developer') then
      begin
        if FGameData[i].Developer <> '' then
          for var d in FGameData[i].Developer.Split([';']) do
            if SameText(Trim(d), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Publisher') then
      begin
        if FGameData[i].Publisher <> '' then
          for var p in FGameData[i].Publisher.Split([';']) do
            if SameText(Trim(p), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Play Mode') then
      begin
        if FGameData[i].PlayMode <> '' then
          for var pm in FGameData[i].PlayMode.Split([';']) do
            if SameText(Trim(pm), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Source') then
      begin
        if FGameData[i].Source <> '' then
          for var s in FGameData[i].Source.Split([';']) do
            if SameText(Trim(s), FilterValue) then begin Match := True; Break; end;
      end
      else if SameText(Category, 'Year') then
      begin
        if (FGameData[i].ReleaseYear > 0) and
           (FGameData[i].ReleaseYear = StrToIntDef(FilterValue, 0)) then
          Match := True;
      end
      else if SameText(Category, 'Favorite') then
      begin
        if SameText(FilterValue, 'Yes') then
          Match := FGameData[i].Favorite
        else if SameText(FilterValue, 'No') then
          Match := not FGameData[i].Favorite;
      end
      else if SameText(Category, 'Star Rating') then
      begin
        if RatingToStars(FGameData[i].StarRating) = FilterValue then
          Match := True;
      end
      else if SameText(Category, 'Rating') then
      begin
        if FGameData[i].Rating <> '' then
          for var r in FGameData[i].Rating.Split([';']) do
            if SameText(Trim(r), FilterValue) then
            begin
              Match := True;
              Break;
            end;
      end
      else if SameText(Category, 'Max Players') then
      begin
        if (FGameData[i].MaxPlayers > 0) and
           (FGameData[i].MaxPlayers = StrToIntDef(FilterValue, 0)) then
          Match := True;
      end;

      if not Match then Continue;
    end;

    // Поиск по названию игры
    if (FSearchText <> '') and
       (Pos(LowerCase(FSearchText), LowerCase(FGameData[i].GameName)) = 0) then
      Continue;

    FFilteredIndices[Count] := i;
    Inc(Count);
  end;

  SetLength(FFilteredIndices, Count);
  ListView1.Items.Count := Length(FFilteredIndices);
  ListView1.Invalidate;

  Caption := Format('%s %d', [SelectedPlatform + ' - ', Length(FFilteredIndices)]);
  if Length(FGameData) <> Length(FFilteredIndices) then
    Caption := Caption + Format(' / %d', [Length(FGameData)]);

  TrayIcon.Hint := Caption;

  ClearGameInfo;
end;

procedure TSGLMainFormHelper.SortGameData;
begin
  TArray.Sort<TGameData>(FGameData,
    TComparer<TGameData>.Construct(
      function(const A, B: TGameData): Integer
      begin
        Result := CompareText(A.GameName, B.GameName);
      end));
end;

procedure TSGLMainFormHelper.UpdateGenreSeriesComboForCurrentPlatform;
begin
  if not FLoadingComplete or FClosing or (csDestroying in ComponentState) then Exit;

  FillGenreSeriesCombo(TabView1.Tabs[TabView1.TabIndex].Caption);
end;

procedure TSGLMainFormHelper.ShowGameByIndex(const ItemIndex: Integer);
var
  RealIndex: Integer;
begin
  if ItemIndex < 0 then Exit;
  if ItemIndex >= Length(FFilteredIndices) then Exit;

  RealIndex := FFilteredIndices[ItemIndex];
  if (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;

  // ===== ТЕКСТ =====
  TitleLabel.Caption := FGameData[RealIndex].GameName;
  DeveloperLabel.Caption := 'Developer: ' + FGameData[RealIndex].Developer;
  PlatformLabel.Caption := 'Platform: ' + FGameData[RealIndex].Platforms;
  if FGameData[RealIndex].ReleaseYear > 0 then
   ReleaseLabel.Caption := 'Release year: ' + IntToStr(FGameData[RealIndex].ReleaseYear)
  else ReleaseLabel.Caption := 'Release year: unknown';
  PublisherLabel.Caption := 'Publisher: ' + FGameData[RealIndex].Publisher;
  GenreLabel.Caption := 'Genre: ' + FGameData[RealIndex].Genre;
  SeriesLabel.Caption := 'Series: ' + FGameData[RealIndex].Series;
  PlayModeLabel.Caption := 'Play Mode: ' + FGameData[RealIndex].PlayMode;
  Label1.Caption := FGameData[RealIndex].Notes;
  ResizeLabelToText(Label1);

  // ===== RUN CAPTION =====
  if FGameData[RealIndex].IsInstalled then
  RunMenuItem.Caption := 'Run' else RunMenuItem.Caption := 'Install';

  // ===== MANUAL =====
  ManualMenuItem.Enabled :=
    FileExists(LaunchBoxDir + '\' + FGameData[RealIndex].Manual);

  // ===== ConfigurationPath =====
  if FGameData[RealIndex].ConfigurationPath = '' then
    ConfigurationMenuItem.Enabled := False
   else
    begin
     //Если игра не установлена нажатие недоступно.
     ConfigurationMenuItem.Enabled := FGameData[RealIndex].IsInstalled;
    end;

  // ===== ЗАПУСКАЕМ ПОТОК ДЛЯ ЗАГРУЗКИ ИЗОБРАЖЕНИЙ =====
  StartImageLoadThread(ItemIndex, RealIndex);
end;

procedure TSGLMainFormHelper.UpdateFullScreenInfo;
var
  RealIdx: Integer;
begin
  // 1. Проверки
  if (ListView1.ItemIndex < 0) or not Assigned(FullScreenForm) then Exit;
  RealIdx := FFilteredIndices[ListView1.ItemIndex];

  // 2. Заполняем инфо-панель
  FullScreenForm.Label1.Caption := FGameData[RealIdx].GameName;
  FullScreenForm.Label2.Caption := GetImageInfoText;
  FullScreenForm.DeveloperLabel.Caption := 'Developer: ' + FGameData[RealIdx].Developer;
  FullScreenForm.PlatformLabel.Caption  := 'Platform: ' + FGameData[RealIdx].Platforms;
  if FGameData[RealIdx].ReleaseYear > 0 then
    FullScreenForm.ReleaseLabel.Caption := 'Release year: ' + IntToStr(FGameData[RealIdx].ReleaseYear)
  else
    FullScreenForm.ReleaseLabel.Caption := 'Release year: unknown';
  FullScreenForm.PublisherLabel.Caption := 'Publisher: ' + FGameData[RealIdx].Publisher;
  FullScreenForm.GenreLabel.Caption     := 'Genre: ' + FGameData[RealIdx].Genre;
  FullScreenForm.SeriesLabel.Caption    := 'Series: ' + FGameData[RealIdx].Series;
  FullScreenForm.PlayModeLabel.Caption  := 'Play Mode: ' + FGameData[RealIdx].PlayMode;
  FullScreenForm.NoteLabel.Caption      := FGameData[RealIdx].Notes;

  // 3. Ширина ScrollBox уже актуальна — считаем высоту заметки
  FullScreenForm.FormResize(nil);
  ResizeLabelToText(FullScreenForm.NoteLabel);
end;

procedure TSGLMainFormHelper.UpdateMenuItemsForCurrentGame;
var
  RealIndex: Integer;
begin
  if ListView1.ItemIndex < 0 then Exit;
  if ListView1.ItemIndex >= Length(FFilteredIndices) then Exit;

  RealIndex := FFilteredIndices[ListView1.ItemIndex];
  if (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;

  // 1. Обновляем IsInstalled (если нужно – актуальная проверка)
  FGameData[RealIndex].IsInstalled := IsGameInstalled(FGameData[RealIndex], nil);

  // 2. Run / Install
  if FGameData[RealIndex].IsInstalled then
    RunMenuItem.Caption := 'Run'
  else
    RunMenuItem.Caption := 'Install';

  // 3. Configuration
  if FGameData[RealIndex].ConfigurationPath = '' then
    ConfigurationMenuItem.Enabled := False
  else
    ConfigurationMenuItem.Enabled := FGameData[RealIndex].IsInstalled;

  // 4. Manual
  ManualMenuItem.Enabled := FileExists(LaunchBoxDir + '\' + FGameData[RealIndex].Manual);

  // 5. Download / Delete archive
  if DirectoryExists(ExtractFilePath(ParamStr(0))+'torrents') and
   FileExists(ExtractFilePath(ParamStr(0))+'torrents\torrents.txt') and
   SGLMainForm.FTorrentConfig.SectionExists(FGameData[RealIndex].Platforms) then
  begin
   DownloadarchiveMenuItem.Visible := IsExoFirstFolder(FGameData[RealIndex].ApplicationPath);
   DeletearchiveMenuItem.Visible   := IsExoFirstFolder(FGameData[RealIndex].ApplicationPath);
   N4.Visible                      := IsExoFirstFolder(FGameData[RealIndex].ApplicationPath);
  end else
  begin
   DownloadarchiveMenuItem.Visible := False;
   DeletearchiveMenuItem.Visible   := False;
   N4.Visible                      := False;
  end;

  // 6. View Images...
  {if Assigned(ViewImagesMenuItem) then
  ViewImagesMenuItem.Enabled :=(ImgCurIndex >= 0) and (ImgList.Count > 0) and
    Assigned(ScreenShotImage.Picture.Graphic);}
end;

procedure TSGLMainFormHelper.LoadImageWithRetry(const FileName: string;
  Image: TImage; MaxRetries: Integer = 1);
var
  WICImage: TWICImage;
  RetryCount: Integer;
  LoadSuccess: Boolean;
begin
  RetryCount := 0;
  LoadSuccess := False;

  while (RetryCount < MaxRetries) and not LoadSuccess do
  begin
    try
      WICImage := TWICImage.Create;
      try
        WICImage.LoadFromFile(FileName);

        if not WICImage.Empty then
        begin
          Image.Picture.Assign(WICImage);
          LoadSuccess := True; // Успех!
        end;
      finally
        WICImage.Free;
      end;

    except
      on E: Exception do
      begin
        Inc(RetryCount);
        // Просто увеличиваем счётчик, никаких пауз
      end;
    end;
  end;

  // Если все попытки неудачны - просто очищаем изображение
  if not LoadSuccess then
    Image.Picture := nil;
end;

procedure TSGLMainFormHelper.StartImageLoadThread(ItemIndex, RealIndex: Integer);
begin
  // Увеличиваем поколение и ставим новое задание
  FImageLoadLock.Enter;
  try
    Inc(FImageGeneration);
    FImageLoadPending := True;
    FImageLoadGameIndex := RealIndex;
    FImageLoadItemIndex := ItemIndex;
  finally
    FImageLoadLock.Leave;
  end;

  // Если поток уже работает — не создаём новый
  if Assigned(FImageLoadThread) then
  begin
    if not FImageLoadThread.Finished then
      Exit;                          // ещё работает — не трогаем
    FreeAndNil(FImageLoadThread);    // ← завершённый освобождаем
  end;

  FImageLoadThread := TThread.CreateAnonymousThread(
    procedure
    var
      CapturedGeneration: Integer;
      LocalGameIndex, LocalItemIndex: Integer;
      LocalPlatform, LocalGameName, LocalReleaseDate, LocalID, LocalForceName: string;
      LocalImgList, QueueList: TStringList;
    begin
      while not (TThread.CurrentThread.CheckTerminated or FClosing) do
      begin
        // === 1. Захватываем задание ===
        FImageLoadLock.Enter;
        try
          if not FImageLoadPending or FClosing then
            Break;

          CapturedGeneration := FImageGeneration;
          LocalGameIndex     := FImageLoadGameIndex;
          LocalItemIndex     := FImageLoadItemIndex;

          LocalPlatform    := FGameData[LocalGameIndex].Platforms;
          LocalGameName    := FGameData[LocalGameIndex].GameName;
          LocalReleaseDate := IntToStr(FGameData[LocalGameIndex].ReleaseYear);
          LocalID          := FGameData[LocalGameIndex].ID;

          if NConfig.ValueExists(LocalPlatform, LocalID) then
            LocalForceName := NConfig.ReadString(LocalPlatform, LocalID, '')
          else
            LocalForceName := '';

          FImageLoadPending := False;   // задание принято
        finally
          FImageLoadLock.Leave;
        end;

        // === 2. Выполняем тяжёлую работу ===
        LocalImgList := TStringList.Create;
        try
          LocalImgList.Duplicates := dupIgnore;
          LocalImgList.CaseSensitive := False;

          FindGameImages(LocalPlatform, LocalGameName, LocalReleaseDate,
                         LocalID, LocalForceName, LocalImgList);

          if TThread.CurrentThread.CheckTerminated or FClosing then Break;

          // === 3. Проверяем, не устарело ли задание ===
          FImageLoadLock.Enter;
          try
            if FImageGeneration <> CapturedGeneration then
              Continue;   // новое задание пришло — пропускаем результат
          finally
            FImageLoadLock.Leave;
          end;

          // === 4. Передаём результат в главный поток ===
          QueueList := LocalImgList;
          LocalImgList := nil;

          TThread.Queue(nil,
            procedure
            begin
              if FClosing or (csDestroying in ComponentState) then
              begin
                QueueList.Free;
                Exit;
              end;

              // Финальная проверка поколения
              if FImageGeneration <> CapturedGeneration then
              begin
                QueueList.Free;
                Exit;
              end;

              ImgList.Clear;
              ImgList.Assign(QueueList);
              QueueList.Free;

              if ImgList.Count > 0 then
              begin
                LoadImageWithRetry(ImgList[0], ScreenShotImage);

                if Assigned(FullScreenForm) and FullScreenForm.Showing then
                  LoadImageWithRetry(ImgList[0], FullScreenForm.FullScreenImage);

                ImgCurIndex := 0;

                if Assigned(FullScreenForm) and FullScreenForm.Showing then
                  FullScreenForm.Label2.Caption := GetImageInfoText;

                if EnabledMiniatures then
                  CreateThumbnails;

                NextImgBtn.Enabled := ImgList.Count > 1;
                PrevImgBtn.Enabled := ImgList.Count > 1;
              end
              else
              begin
                ScreenShotImage.Picture := nil;
                ImgCurIndex := -1;
                if Assigned(FullScreenForm) and FullScreenForm.Showing then
                 begin
                  FullScreenForm.FullScreenImage.Picture := nil;
                  FullScreenForm.Label2.Caption := GetImageInfoText;
                 end;
                NextImgBtn.Enabled := False;
                PrevImgBtn.Enabled := False;
              end;
            end);
        finally
          if Assigned(LocalImgList) then
            LocalImgList.Free;
        end;

        Sleep(40);
      end;
    end);

  FImageLoadThread.FreeOnTerminate := False;
  FImageLoadThread.Start;
end;

procedure TSGLMainFormHelper.FindGameImages(const Platforms, GameName, ReleaseDate, ID, ForcedName: string; ImageList: TStringList);
var
  PlatformDir: string;
  PlatformFiles: TStringDynArray;
  Year, BaseNameNoYear, BaseNameWithYear, BaseNameWithYearNoSpace: string;
  PriorityFolders, ExcludedFolders: TArray<string>;
  Folder: string;
  FilePath, FileName: string;

  function OneLine(const s: string): string;
  const
    BadChars1     = ':"''/\<>|?*[]''';  // Старые, критические — заменяем первыми
    //BadChars2     = '?:';         // Новые дополнительные символы (добавьте свои)
  var
    i: Integer;
  begin
   Result := s;

   // Сначала заменяем старые запрещённые символы
   for i := 1 to Length(BadChars1) do
     Result := StringReplace(Result, BadChars1[i], '_', [rfReplaceAll]);

   // Потом — новые дополнительные
   {for i := 1 to Length(BadChars2) do
     Result := StringReplace(Result, BadChars2[i], '_', [rfReplaceAll]);}

   Result := StringReplace(Result, Char($00B3), '#U00b3', [rfReplaceAll]);
   Result := StringReplace(Result, Char($00E9), 'e', [rfReplaceAll]);
   Result := StringReplace(Result, Char($00E0), 'a', [rfReplaceAll]);
   Result := StringReplace(Result, Char($00FF), 'y', [rfReplaceAll]);
   {for i := 1 to Length(Result) do
    if Result[i] in ['?', ':'] then Result[i] := '_';}
  end;

  function IsValidMatch(const FileName, BaseName: string): Boolean;
  var
    NextChar: Char;
  begin
    // Точное совпадение
    if SameText(FileName, BaseName) then
      Exit(True);

    // Совпадение с дефисом и номером (например, Caesar-00)
    if StartsText(BaseName + '-', FileName) then
      Exit(True);

    // Совпадение с годом в скобках (например, Caesar(1998))
    if StartsText(BaseName + '(', FileName) then
      Exit(True);

    // Совпадение с годом и пробелом (например, Caesar (1998))
    if StartsText(BaseName + ' (', FileName) then
      Exit(True);

    // Если имя файла длиннее базового имени
    if Length(FileName) > Length(BaseName) then
    begin
      // Проверяем, что начинается с BaseName
      if StartsText(BaseName, FileName) then
      begin
        NextChar := FileName[Length(BaseName) + 1];
        // Следующий символ НЕ должен быть буквой или цифрой
        // (это означало бы продолжение имени, как в "Caesar II")
        if CharInSet(NextChar, ['A'..'Z', 'a'..'z', '0'..'9']) then
          Exit(False);
      end;
    end;

    Result := False;
  end;

  function MatchForcedNumberedName(const FileName, ForcedName: string): Boolean;
  var
    i: Integer;
    Num: string;
  begin
    for i := 0 to 20 do
    begin
      Num := Format('%.2d', [i]); // 00 .. 20
      if SameText(FileName, ForcedName + '-' + Num) then
        Exit(True);
    end;
    Result := False;
  end;

  function MatchesName(const FileName: string): Boolean;
  begin
    if ForcedName <> '' then
      Result := SameText(FileName, ForcedName) or
                StartsText(ForcedName + '-', FileName) or
                MatchForcedNumberedName(FileName, ForcedName)
    else
      Result := IsValidMatch(FileName, BaseNameNoYear) or
                ((BaseNameWithYear <> '')        and IsValidMatch(FileName, BaseNameWithYear)) or
                ((BaseNameWithYearNoSpace <> '') and IsValidMatch(FileName, BaseNameWithYearNoSpace));
  end;

  procedure TryAddFromFolder(const BaseFolder: string);
  var
    Prefix: string;
    j: Integer;
  begin
    Prefix := IncludeTrailingPathDelimiter(PlatformDir) +
              IncludeTrailingPathDelimiter(BaseFolder);

    for j := 0 to High(PlatformFiles) do
    begin
      if TThread.CurrentThread.CheckTerminated then Exit;
      FilePath := PlatformFiles[j];
      if not StartsText(Prefix, FilePath) then Continue;

      FileName := OneLine(TPath.GetFileNameWithoutExtension(FilePath));
      if MatchesName(FileName) then
        ImageList.Add(FilePath);
    end;
  end;

begin
  // очищаем список результатов
  ImageList.Clear;

  // путь к папке платформы
  PlatformDir := IncludeTrailingPathDelimiter(LaunchBoxDir) + 'Images\' + Platforms;

  // Единственное чтение с диска — и только при первом обращении к платформе
  PlatformFiles := GetPlatformImageFiles(Platforms);
  if Length(PlatformFiles) = 0 then Exit;

  Year                    := ReleaseDate;
  BaseNameNoYear          := OneLine(GameName);
  BaseNameWithYear        := '';
  BaseNameWithYearNoSpace := '';

  if Year <> '' then
  begin
    BaseNameWithYear        := OneLine(GameName + ' (' + Year + ')');
    BaseNameWithYearNoSpace := OneLine(GameName + '(' + Year + ')');
  end;

  PriorityFolders := [
    'Screenshot - Gameplay',
    'Box - Front',
    'Box - Back',
    'Disc'
  ];
  ExcludedFolders := ['Screenshot - Game Title'];

  // Проход 1: приоритетные папки — фильтр по префиксу, без диска
  for Folder in PriorityFolders do
    TryAddFromFolder(Folder);

  // Проход 2: если мало — проходим по всему кэшу
  if ImageList.Count < 2 then
  begin
    for FilePath in PlatformFiles do
    begin
      if TThread.CurrentThread.CheckTerminated or FClosing then Exit;

      var InPriority := False;
      for Folder in PriorityFolders do
        if Pos(IncludeTrailingPathDelimiter(Folder), FilePath) > 0 then
        begin
          InPriority := True;
          Break;
        end;
      if InPriority then Continue;

      var IsExcluded := False;
      for Folder in ExcludedFolders do
        if Pos(IncludeTrailingPathDelimiter(Folder), FilePath) > 0 then
        begin
          IsExcluded := True;
          Break;
        end;
      if IsExcluded then Continue;

      FileName := OneLine(TPath.GetFileNameWithoutExtension(FilePath));
      if MatchesName(FileName) then
        ImageList.Add(FilePath);
    end;
  end;

  // Проход 3: fallback по GUID
  if (ImageList.Count = 0) and (ID <> '') then
  begin
    BaseNameNoYear          := OneLine(ID);
    BaseNameWithYear        := '';
    BaseNameWithYearNoSpace := '';

    for Folder in PriorityFolders do
      TryAddFromFolder(Folder);
  end;
end;

function TSGLMainFormHelper.GetPlatformImageFiles(const Platform: string): TStringDynArray;
var
  PlatformDir: string;
begin
  Result := nil;
  if (Platform = '') or not Assigned(FImageFileCache) then Exit;

  FImageFileCacheLock.Enter;
  try
    if not FImageFileCache.TryGetValue(Platform, Result) then
    begin
      PlatformDir := IncludeTrailingPathDelimiter(LaunchBoxDir) + 'Images\' + Platform;
      if TDirectory.Exists(PlatformDir) then
        Result := TDirectory.GetFiles(PlatformDir, '*.*', TSearchOption.soAllDirectories)
      else
        Result := nil;
      FImageFileCache.Add(Platform, Result);
    end;
  finally
    FImageFileCacheLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.ScanXMLFromDir(const Dir: string);
var
  XMLFiles: TStringDynArray;
  CacheFile: string;
  i: Integer;
  UseBinaryCache: Boolean;
begin
  FActualGameCount := 0;
  SetLength(FGameData, 4096);
  FGameDict.Clear;

  CacheFile := ExtractFilePath(ParamStr(0)) + ExtractFileName(ChangeFileExt(ParamStr(0),'.bin'));

  XMLFiles := TDirectory.GetFiles(Dir, '*.xml', TSearchOption.soTopDirectoryOnly);
  FTotalXMLFiles := Length(XMLFiles);

  if Length(XMLFiles) = 0 then
  begin
    Caption := 'No XML files found in ' + Dir;
    TrayIcon.Hint := Caption;
    Exit;
  end;

  UseBinaryCache := FConfig.ReadBool('SGAllSettings', 'UseBinaryCache', False);

  // ← Пробуем загрузить из кэша
  if UseBinaryCache and IsCacheValid(CacheFile, Dir) and LoadGameCache(CacheFile) then
  begin
    TThread.Queue(nil, procedure begin
      if not FClosing then Caption := 'Loaded from cache...';
    end);
  end
  else
  begin
    LoadXMLFilesMultiThreaded(XMLFiles);
    SetLength(FGameData, FActualGameCount);
    FGameDict.Clear;
    FGameDict.TrimExcess;
    if Length(FGameData) > 1 then
      SortGameData;
    // Сохраняем кэш только если режим бинарного кэша включён
    if UseBinaryCache then
    begin
      SaveGameCache(CacheFile, XMLFiles);
      // Перезапускаемся только при первом создании кэша
      if not FLoadingComplete then
      begin
        TThread.Queue(nil,
          procedure
          begin
           if MessageDlg('The application needs to restart to apply the changes. Restart now?',
                mtConfirmation, [mbYes, mbNo], 0) = mrYes then
            begin
             RegIni(True);
             RestartApplication(FClosing);
            end;
          end);
      end;
    end;
  end;

  // IsInstalled — всегда проверяем по файловой системе (не кэшируем)
  for i := 0 to FActualGameCount - 1 do
  begin
    if FClosing or (csDestroying in ComponentState) then Exit;
    FGameData[i].IsInstalled := IsGameInstalled(FGameData[i], nil);
  end;

  SetLength(FFilteredIndices, Length(FGameData));
  for i := 0 to High(FGameData) do
    FFilteredIndices[i] := i;
end;

procedure TSGLMainFormHelper.LoadXMLToArrayThreadSafe(const XMLFileName: string);
var
  PlatformFromFile: string;
  Stats: TXMLParseStats;
begin
  PlatformFromFile := ChangeFileExt(ExtractFileName(XMLFileName), '');

  Stats := ParseXMLRecords(XMLFileName, 'Game',
    function(const GetField: TGetXMLFieldFunc): Boolean
    var
      G: TGameData;
    begin
      FillChar(G, SizeOf(G), 0);
      G.GameName := Trim(GetField('Title'));
      Result := G.GameName <> ''; // без Title запись отклоняется — попадёт в Stats.RecordsRejected
      if not Result then Exit;

      G.ApplicationPath   := GetField('ApplicationPath');
      G.Platforms         := Trim(GetField('Platform'));
      G.Developer         := Trim(GetField('Developer'));
      G.Publisher         := Trim(GetField('Publisher'));
      G.Genre             := Trim(GetField('Genre'));
      G.Series            := Trim(GetField('Series'));
      G.ReleaseYear       := StrToIntDef(Copy(Trim(GetField('ReleaseDate')), 1, 4), 0);
      G.Notes             := Trim(GetField('Notes'));
      G.Manual            := Trim(GetField('ManualPath'));
      G.ConfigurationPath := Trim(GetField('ConfigurationPath'));
      G.RootFolder        := Trim(GetField('RootFolder'));
      G.ID                := Trim(GetField('ID'));
      G.CommandLine       := Trim(GetField('CommandLine'));
      G.PlayMode          := Trim(GetField('PlayMode'));
      G.Source            := Trim(GetField('Source'));
      G.ConfigurationCommandLine := Trim(GetField('ConfigurationCommandLine'));
      G.Emulator          := Trim(GetField('Emulator'));
      G.Favorite          := SameText(Trim(GetField('Favorite')), 'true');
      G.StarRating        := RoundRating(GetField('CommunityStarRating'));
      G.Rating            := Trim(GetField('Rating'));
      G.MaxPlayers        := StrToIntDef(Trim(GetField('MaxPlayers')), 0);

      if G.Platforms = '' then
        G.Platforms := PlatformFromFile;

      AddGameToArray(G);
    end,
    procedure(const Msg: string)
    begin
      // Сюда — существующий в проекте механизм логирования, если есть.
      // Без этого диагностика (обрезанный файл, отклонённые записи)
      // просто печаталась бы в никуда через OutputDebugString ниже.
      OutputDebugString(PChar(Msg));
    end);

  // При желании можно среагировать на Stats.Truncated здесь же —
  // например, показать пользователю предупреждение, что XML-файл
  // обрезан и часть библиотеки могла не загрузиться.
  // if Stats.Truncated then
  //   ShowMessage(Format('Файл %s повреждён или обрезан, часть игр не загружена', [XMLFileName]));
end;

procedure TSGLMainFormHelper.LoadXMLFilesMultiThreaded(const XMLFiles: TStringDynArray);
var
  ThreadCount: Integer;
  Threads: TArray<TThread>;
  I: Integer;
  NextFileIdx: Integer;  // атомарный индекс следующего файла для обработки
  LoadedCount: Integer;  // атомарный счётчик завершённых файлов
begin
  ThreadCount := TThread.ProcessorCount;
  if ThreadCount > Length(XMLFiles) then ThreadCount := Length(XMLFiles);
  if ThreadCount < 1 then ThreadCount := 1;

  NextFileIdx := 0;
  LoadedCount := 0;
  SetLength(Threads, ThreadCount);

  // Все потоки одинаковые — нет проблемы захвата переменных замыканием.
  // Каждый поток сам атомарно берёт следующий свободный файл из очереди.
  for I := 0 to ThreadCount - 1 do
  begin
    Threads[I] := TThread.CreateAnonymousThread(
      procedure
      var
        MyIdx: Integer;
        Loaded: Integer;
        LastUpdate: Cardinal;  // локальная для каждого потока — нет race condition
      begin
        CoInitialize(nil);
        LastUpdate := GetTickCount;
        try
          while True do
          begin
            if TThread.CurrentThread.CheckTerminated or FClosing then Break;

            // Атомарно берём следующий файл из очереди
            MyIdx := TInterlocked.Increment(NextFileIdx) - 1;
            if MyIdx >= Length(XMLFiles) then Break;  // все файлы разобраны

            // Игры добавляются в FGameData через AddGameToArray внутри (с блокировкой)
            LoadXMLToArrayThreadSafe(XMLFiles[MyIdx]);

            Loaded := TInterlocked.Increment(LoadedCount);

            // Прогресс — обновляем не чаще раза в 150 мс
            if (GetTickCount - LastUpdate > 150) or (Loaded = FTotalXMLFiles) then
            begin
              var CapturedLoaded := Loaded;
              var CapturedName := ChangeFileExt(ExtractFileName(XMLFiles[MyIdx]), '');
              TThread.Queue(nil,
                procedure
                begin
                  if not FClosing then
                  begin
                    Caption := Format('Loading - %s (%d%%)',
                      [CapturedName, CapturedLoaded * 100 div FTotalXMLFiles]);
                    TrayIcon.Hint := Caption;
                  end;
                end);
              LastUpdate := GetTickCount;
            end;
          end;
        finally
          CoUninitialize;
        end;
      end
    );

    Threads[I].FreeOnTerminate := False;
    Threads[I].Start;
  end;

  // Ожидаем завершения всех потоков
  for I := 0 to High(Threads) do
  begin
    Threads[I].WaitFor;
    FreeAndNil(Threads[I]);
  end;
end;

procedure TSGLMainFormHelper.RefreshInstalledStatus;
var
  i: Integer;
begin
  if not FLoadingComplete then Exit;
  if FActualGameCount = 0 then Exit;
  if FClosing or (csDestroying in ComponentState) then Exit;

  for i := 0 to FActualGameCount - 1 do
  begin
    if FClosing or (csDestroying in ComponentState) then Exit;
    FGameData[i].IsInstalled := IsGameInstalled(FGameData[i], nil);
  end;

  FLastInstalledRefresh := Now;
end;

procedure TSGLMainFormHelper.DoProcessPendingTabChange(Sender: TObject);
// Функция для переключение вкладок
begin
  FTabChangeTimer.Enabled := False;

  FTabChangeLock.Enter;
  try
    if FPendingTabIndex >= 0 then
    begin
      PerformTabChange(FPendingTabIndex);
      FPendingTabIndex := -1;
    end;
    FIsChangingTab := False;
  finally
    FTabChangeLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.PerformTabChange(NewTabIndex: Integer);
// Функция для переключение вкладок
var
  SelectedPlatform: string;
  RedrawRestored: Boolean;
  SavedCategory: Integer;
begin
  if not FLoadingComplete or (csDestroying in ComponentState) then Exit;
  if (NewTabIndex < 0) or (NewTabIndex >= TabView1.Tabs.Count) then
    Exit;

  SavedCategory := ComboBox1.ItemIndex;  // сохраняем текущую категорию

  // Инвалидируем любой текущий и ожидающий поиск изображений
  FImageLoadLock.Enter;
    try
     Inc(FImageGeneration);      // ← поток увидит несовпадение и бросит результат
     FImageLoadPending := False; // ← новых запросов не брать
    finally
      FImageLoadLock.Leave;
    end;

  if Assigned(FImageLoadThread) and not FImageLoadThread.Finished then
  begin
    FImageLoadThread.Terminate;
    FImageLoadThread.WaitFor;
    FreeAndNil(FImageLoadThread);
  end
  else
    FreeAndNil(FImageLoadThread);

  FImageFileCacheLock.Enter;
  try
    if FImageFileCache.Count > 4 then
      FImageFileCache.Clear;
  finally
    FImageFileCacheLock.Leave;
  end;

  if (NewTabIndex < 0) or (NewTabIndex >= TabView1.Tabs.Count) then
    Exit;

  TabView1.TabIndex := NewTabIndex;
  SyncNavViewSelection;
  SelectedPlatform := TabView1.Tabs[NewTabIndex].Caption;

  // --- Замораживаем отрисовку ListView полностью ---
  SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(False), 0);
  RedrawRestored := False;
  try
    ClearGameInfo;
    ClearTileCache;
    SetupListViewColumns;

    // --- Вкладка "Installed": RefreshInstalledStatus уходит в фон ---
    if SameText(SelectedPlatform, 'Installed') then
    begin
      // 1. Сразу применяем фильтр по уже имеющимся IsInstalled —
      //    они вычислены при ScanXMLFromDir / прошлом RefreshInstalledStatus
      ListView1.Items.BeginUpdate;
      try
        UpdateGenreSeriesComboForCurrentPlatform;
        ComboBox1.ItemIndex := SavedCategory;
        ApplyFilters;
      finally
        ListView1.Items.EndUpdate;
      end;
      AutoSizeListViewColumns;

      // 2. Размораживаем — юзер СРАЗУ видит список
      SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(True), 0);
      RedrawWindow(ListView1.Handle, nil, 0,
        RDW_ERASE or RDW_FRAME or RDW_INVALIDATE or RDW_ALLCHILDREN);
      RedrawRestored := True;

      // 2a. Выделяем первый элемент (если список не пуст)
      ActiveControl := ListView1;
      if ListView1.Items.Count > 0 then
      begin
        ListView1.ItemIndex := 0;
        ListView1.Items[0].Selected := True;
        ListView1.Items[0].MakeVisible(False);
      end;

      // 3. Фоновое обновление — только если данные устарели
      if (Now - FLastInstalledRefresh) * SecsPerDay >= 10 then
      begin
        var RefreshTh := TThread.CreateAnonymousThread(
          procedure
          var
            LocalChanged: Boolean;
          begin
            LocalChanged := False;

            // Собираем изменения локально, не трогая UI
            for var J := 0 to FActualGameCount - 1 do
            begin
              if FClosing or TThread.CurrentThread.CheckTerminated then Exit;

              var OldInstalled := FGameData[J].IsInstalled;
              var NewInstalled := IsGameInstalled(FGameData[J], nil);

              if NewInstalled <> OldInstalled then
              begin
                FGameData[J].IsInstalled := NewInstalled;
                LocalChanged := True;
              end;
            end;

            FLastInstalledRefresh := Now;

            // Обновляем UI только если что-то реально изменилось
            if not LocalChanged then Exit;

            TThread.Queue(nil,
              procedure
              begin
                if FClosing or (csDestroying in ComponentState) then Exit;
                if not SameText(TabView1.Tabs[TabView1.TabIndex].Caption, 'Installed') then Exit;

                var CurItem := ListView1.ItemIndex;

                SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(False), 0);
                try
                  ListView1.Items.BeginUpdate;
                  try
                    ApplyFilters;
                  finally
                    ListView1.Items.EndUpdate;
                  end;
                  AutoSizeListViewColumns;
                finally
                  SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(True), 0);
                  RedrawWindow(ListView1.Handle, nil, 0,
                    RDW_ERASE or RDW_FRAME or RDW_INVALIDATE or RDW_ALLCHILDREN);
                end;

                // Сохраняем выделение, если возможно
                if (CurItem >= 0) and (CurItem < ListView1.Items.Count) then
                begin
                  ListView1.ItemIndex := CurItem;
                  ListView1.Items[CurItem].Selected := True;
                  ListView1.Items[CurItem].MakeVisible(False);
                end
                else if ListView1.Items.Count > 0 then
                begin
                  ListView1.ItemIndex := 0;
                  ListView1.Items[0].Selected := True;
                  ListView1.Items[0].MakeVisible(False);
                end;
              end);
          end);
          RefreshTh.FreeOnTerminate := True;   // ← КЛЮЧЕВОЕ
          RefreshTh.Start;
      end;

      Exit;
    end;

    // --- Остальные вкладки ---
    ListView1.Items.BeginUpdate;
    try
      UpdateGenreSeriesComboForCurrentPlatform;
      ComboBox1.ItemIndex := SavedCategory;  // восстанавливаем после обновления
      ApplyFilters;
    finally
      ListView1.Items.EndUpdate;
    end;
    AutoSizeListViewColumns;

  finally
    if not RedrawRestored then
    begin
      SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(True), 0);
      RedrawWindow(ListView1.Handle, nil, 0,
        RDW_ERASE or RDW_FRAME or RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;

  ActiveControl := ListView1;
  if ListView1.Items.Count > 0 then
  begin
    ListView1.ItemIndex := 0;
    ListView1.Items[0].Selected := True;
    ListView1.Items[0].MakeVisible(False);
  end;
end;

procedure TSGLMainFormHelper.SetupListViewColumns;
// управляет колонками All и Installed и Favorites для отображения платформы
var
  SelectedPlatform: string;
  Col: TListColumn;
  NeedPlatformCol: Boolean;
begin
  if TabView1.Tabs.Count = 0 then Exit;
  SelectedPlatform := TabView1.Tabs[TabView1.TabIndex].Caption;
  NeedPlatformCol := SameText(SelectedPlatform, 'All') or
                     SameText(SelectedPlatform, 'Installed') or
                     SameText(SelectedPlatform, 'Favorites');

  ListView1.Columns.BeginUpdate;
  try
    ListView1.Columns.Clear;

    Col := ListView1.Columns.Add;
    Col.Caption := 'Name';
    Col.AutoSize := False;

    if NeedPlatformCol then
    begin
      Col := ListView1.Columns.Add;
      Col.Caption := 'Platform';
      Col.AutoSize := False;
    end;
  finally
    ListView1.Columns.EndUpdate;
  end;
end;

procedure TSGLMainFormHelper.AutoSizeListViewColumns;
// управляет размеры колонками ListView
var
  i, RealIndex: Integer;
  PlatWidth, MaxPlatWidth, Padding: Integer;
  SaveFont: TFont;
begin
  // Одна колонка — просто растягиваем на всю ширину
  if ListView1.Columns.Count < 2 then
  begin
    if ListView1.Columns.Count >= 1 then
      ListView1.Column[0].Width := ListView1.Width - 20;
    Exit;
  end;

  Padding := 16; // отступы внутри ячейки

  // Минимальная ширина — по заголовку "Platform"
  SaveFont := TFont.Create;
  try
    SaveFont.Assign(ListView1.Canvas.Font);
    ListView1.Canvas.Font.Style := [fsBold]; // заголовок обычно жирный
    MaxPlatWidth := ListView1.Canvas.TextWidth('Platform') + Padding;
    ListView1.Canvas.Font.Assign(SaveFont);
  finally
    SaveFont.Free;
  end;

  // Перебираем отфильтрованные игры и ищем максимальную ширину платформы
  if FLoadingComplete then
  begin
    ListView1.Canvas.Font := ListView1.Font;
    for i := 0 to High(FFilteredIndices) do
    begin
      RealIndex := FFilteredIndices[i];
      if (RealIndex >= 0) and (RealIndex < Length(FGameData)) then
      begin
        PlatWidth := ListView1.Canvas.TextWidth(FGameData[RealIndex].Platforms) + Padding;
        if PlatWidth > MaxPlatWidth then
          MaxPlatWidth := PlatWidth;
      end;
    end;
  end;

  // Ограничиваем: платформа занимает не более 40% ширины списка
  if MaxPlatWidth > (ListView1.Width - 20) * 2 div 5 then
    MaxPlatWidth := (ListView1.Width - 20) * 2 div 5;

  ListView1.Column[1].Width := MaxPlatWidth;
  ListView1.Column[0].Width := ListView1.Width - 20 - MaxPlatWidth;
end;

procedure TSGLMainFormHelper.SelectionTimerTimer(Sender: TObject);
begin
  FSelectionTimer.Enabled := False;
  if FClosing then Exit;

  if (FPendingItemIndex >= 0) and
     (FPendingItemIndex < ListView1.Items.Count) then
  begin
    if ListView1.Selected <> nil then
      ShowGameByIndex(FPendingItemIndex);
  end;

  FPendingItemIndex := -1;

  // Периодически подчищаем раздувшийся кэш плиток
  if Assigned(FTileCache) and (FTileCache.Count > 0) then
    TrimTileCache;
end;

function TSGLMainFormHelper.GetLanguagesPack(const Platform: string): TStringList;
begin
  Result := nil;
  if Platform = '' then Exit;
  if not Assigned(FLangPackCache) then Exit;

  FLangPackLock.Enter;
  try
    if not FLangPackCache.TryGetValue(Platform, Result) then
    begin
      Result := TStringList.Create;
      Result.Delimiter       := ';';
      Result.StrictDelimiter := True;
      Result.DelimitedText   := FConfig.ReadString('LanguagesPack', Platform, '');
      FLangPackCache.Add(Platform, Result);
    end;
  finally
    FLangPackLock.Leave;
  end;
end;

//----Для миниатюр----
//------------------------------------------------------------------------------
procedure TSGLMainFormHelper.CreateThumbnails;
var
  i: Integer;
begin
  // 1. Останавливаем всё старое
  FThumbnailLock.Enter;
  try
    FThumbnailCancel := True;
  finally
    FThumbnailLock.Leave;
  end;

  if Assigned(FThumbnailLoadThread) then
  begin
    FThumbnailLoadThread.Terminate;
    FThumbnailLoadThread.WaitFor;
    FreeAndNil(FThumbnailLoadThread);
  end;

  // 2. Полная очистка
  while FlowPanel1.ControlCount > 0 do
    FlowPanel1.Controls[0].Free;

  FSelectedPanel := nil;
  FCurrentThumbnailIndex := 0;
  ImgCurIndex := -1;

  ScrollBox2.HorzScrollBar.Position := 0;

  ScrollBox2.HorzScrollBar.Visible := True;
  ScrollBox2.HorzScrollBar.Tracking := True;
  ScrollBox2.VertScrollBar.Visible := False;

  FlowPanel1.Align := alNone;
  FlowPanel1.AutoSize := False;
  FlowPanel1.FlowStyle := fsLeftRightTopBottom;
  FlowPanel1.Left := 0;
  FlowPanel1.Top := 0;
  FlowPanel1.AutoWrap := False;
  FlowPanel1.Height := FThumbWidth + (PADDING2 * 2) + 4; // 4 — это бордер/отступ панели
  FlowPanel1.Width  := 0; // сбросим ширину перед расчётом

  ScrollBox2.VertScrollBar.Visible := False;
  ScrollBox2.HorzScrollBar.Visible := True;

  SetLength(FAllImageFiles, ImgList.Count);
  for i := 0 to ImgList.Count - 1 do
    FAllImageFiles[i] := ImgList[i];

  if Length(FAllImageFiles) = 0 then
  begin
    FlowPanel1.Width := 0;
    ScrollBox2.HorzScrollBar.Range := 0;
    ScreenShotImage.Picture.Assign(nil);
    Exit;
  end;

  // 3. Сразу показываем первое изображение
  Inc(FThumbnailGeneration);
  ShowFirstImageAsync;

  // 4. Запускаем загрузку миниатюр
  StartThumbnailLoadThread;
end;

procedure TSGLMainFormHelper.ThumbnailClick(Sender: TObject);
var
  Pnl: TPanel;
  ClickedIndex: Integer;
  FilePath: string;
  ThumbWidth: Integer;
  ScrollPos: Integer;
begin
  // Определяем панель, по которой кликнули
  if Sender is TPanel then
    Pnl := TPanel(Sender)
  else if Sender is TImage then
    Pnl := TPanel(TImage(Sender).Parent)
  else
    Exit;

  // Проверяем, что индекс валидный
  ClickedIndex := Pnl.Tag;
  if (ClickedIndex < 0) or (ClickedIndex >= Length(FAllImageFiles)) then
    Exit;

  FilePath := FAllImageFiles[ClickedIndex];
  if not TFile.Exists(FilePath) then
    Exit;

  // Сохраняем текущий индекс
  ImgCurIndex := ClickedIndex;

  // Визуальное выделение
  HighlightSelected(Pnl);

  // Загружаем полноразмерное изображение
  LoadFullImageAsync(FilePath);

  // Прокрутка к выбранной миниатюре
  ThumbWidth := FThumbWidth + 8 + (PADDING2 * 2);
  ScrollPos := (ClickedIndex * ThumbWidth) - (ScrollBox2.ClientWidth div 2) + (ThumbWidth div 2);

  if ScrollPos < 0 then
    ScrollPos := 0;
  if ScrollPos > ScrollBox2.HorzScrollBar.Range - ScrollBox2.ClientWidth then
    ScrollPos := ScrollBox2.HorzScrollBar.Range - ScrollBox2.ClientWidth;

  ScrollBox2.HorzScrollBar.Position := ScrollPos;
end;

procedure TSGLMainFormHelper.HighlightSelected(APanel: TPanel);
// Управляет визуальным выделением выбранной миниатюры
// - Убирает рамку с предыдущей выбранной панели (если была)
// - Устанавливает рамку (BevelOuter := bvLowered) на текущей выбранной панели
// - Сохраняет ссылку на текущую выбранную панель в FSelectedPanel
begin
  // Убираем выделение с предыдущей панели
  if Assigned(FSelectedPanel) then
    FSelectedPanel.BevelOuter := bvNone;

  // Сохраняем новую выбранную панель и выделяем её
  FSelectedPanel := APanel;
  FSelectedPanel.BevelOuter := bvLowered; // Рамка для выделения
end;

procedure TSGLMainFormHelper.StartThumbnailLoadThread;
begin
  // Останавливаем старый поток, если ещё работает
  if (FThumbnailLoadThread <> nil) and not FThumbnailLoadThread.Finished then
  begin
    FThumbnailCancel := True;
    FThumbnailLoadThread.Terminate;
    FThumbnailLoadThread.WaitFor;
    FreeAndNil(FThumbnailLoadThread);
  end
  else if FThumbnailLoadThread <> nil then
    FreeAndNil(FThumbnailLoadThread);

  // Сбрасываем флаги под защитой блокировки
  FThumbnailLock.Enter;
  try
    FThumbnailCancel := False;
    FThumbnailPending := True;
    FCurrentThumbnailIndex := 0;
  finally
    FThumbnailLock.Leave;
  end;

  // Всегда создаём свежий поток
  FThumbnailLoadThread := TThread.CreateAnonymousThread(ThumbnailLoadThreadProc);
  FThumbnailLoadThread.FreeOnTerminate := False;
  FThumbnailLoadThread.Start;
end;

procedure TSGLMainFormHelper.ThumbnailLoadThreadProc;
var
  LocalCancel: Boolean;
  BatchSize: Integer;
  i, EndIndex: Integer;
begin
  BatchSize := 6; // можно сделать 8–10, в зависимости от производительности

  while not (TThread.CurrentThread.CheckTerminated or FClosing) do
  begin
    var ShouldBreak := False;
    FThumbnailLock.Enter;
    try
      if not FThumbnailPending or FThumbnailCancel or FClosing then
        ShouldBreak := True
      else
        LocalCancel := FThumbnailCancel;
    finally
      FThumbnailLock.Leave; // вызывается ровно один раз
    end;
    if ShouldBreak then Break;

    if LocalCancel then Break;

    // Вычисляем, сколько грузить в этом батче
    EndIndex := Min(FCurrentThumbnailIndex + BatchSize, Length(FAllImageFiles));

    if FCurrentThumbnailIndex >= EndIndex then Break;

    // Загружаем батч в потоке
    for i := FCurrentThumbnailIndex to EndIndex - 1 do
    begin
      if TThread.CurrentThread.CheckTerminated or FThumbnailCancel or FClosing then
        Break;

      CreateThumbnailSafe(FAllImageFiles[i], i);
    end;

    FCurrentThumbnailIndex := EndIndex;

    // Обновляем UI в главном потоке
    TThread.Queue(nil, UpdateThumbnailsUI);

    if FCurrentThumbnailIndex >= Length(FAllImageFiles) then
      Break; // всё загрузили

    Sleep(10); // небольшая пауза между батчами
  end;

  FThumbnailLock.Enter;
  try
    FThumbnailPending := False;
  finally
    FThumbnailLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.CreateThumbnailSafe(const FilePath: string; Index: Integer);
var
  Gen: Integer;
begin
  if FThumbnailCancel or FClosing then Exit;
  Gen := FThumbnailGeneration;

  TThread.Queue(nil,
    procedure
    var
      Pnl: TPanel;
      Img: TImage;
      WIC: TWICImage;
      ThumbBmp: TBitmap;
      SrcRect, DstRect: TRect;
      ScaleW, ScaleH: Double;
      NewWidth, NewHeight, OffsetX, OffsetY: Integer;
    begin
      if Gen <> FThumbnailGeneration then Exit;
      if FThumbnailCancel or FClosing or (csDestroying in ComponentState) then Exit;
      if not TFile.Exists(FilePath) then Exit;

      ThumbBmp := nil;
      WIC := nil;
      try
        WIC := TWICImage.Create;
        WIC.LoadFromFile(FilePath);

        if WIC.Empty or (WIC.Width <= 0) or (WIC.Height <= 0) then Exit;

        ThumbBmp := TBitmap.Create;
        ThumbBmp.PixelFormat := pf32bit;
        ThumbBmp.SetSize(FThumbWidth, FThumbHeight);
        ThumbBmp.AlphaFormat := afIgnored {включение ALFA afDefined};

        // Фон
        ThumbBmp.Canvas.Brush.Color := RGB(30, 30, 35);
        ThumbBmp.Canvas.FillRect(Rect(0, 0, FThumbWidth, FThumbHeight));

        // === УЛУЧШЕННОЕ СГЛАЖИВАНИЕ ===
        SetStretchBltMode(ThumbBmp.Canvas.Handle, HALFTONE);
        SetBrushOrgEx(ThumbBmp.Canvas.Handle, 0, 0, nil);

        // Дополнительные настройки качества
        SetGraphicsMode(ThumbBmp.Canvas.Handle, GM_ADVANCED);

        // ========== ЛОГИКА РАЗМЕРА (без изменения разрешения миниатюры) ==========
        ScaleW := FThumbWidth / WIC.Width;
        ScaleH := FThumbHeight / WIC.Height;

        if (ScaleW > 1) and (ScaleH > 1) then
        begin
          // Картинка меньше миниатюры — центрируем без растяжения
          NewWidth  := WIC.Width;
          NewHeight := WIC.Height;
        end
        else
        begin
          // Картинка больше — вписываем с сохранением пропорций
          if ScaleW < ScaleH then
          begin
            NewWidth  := FThumbWidth;
            NewHeight := Round(WIC.Height * ScaleW);
          end
          else
          begin
            NewHeight := FThumbHeight;
            NewWidth  := Round(WIC.Width * ScaleH);
          end;
        end;

        OffsetX := (FThumbWidth  - NewWidth)  div 2;
        OffsetY := (FThumbHeight - NewHeight) div 2;

        DstRect := Rect(OffsetX, OffsetY, OffsetX + NewWidth, OffsetY + NewHeight);
        SrcRect := Rect(0, 0, WIC.Width, WIC.Height);

        // Главное улучшение — StretchDraw с HALFTONE + GM_ADVANCED
        ThumbBmp.Canvas.StretchDraw(DstRect, WIC);

        // Создание панели и изображения (остаётся без изменений)
        Pnl := TPanel.Create(Self);
        Pnl.Parent := FlowPanel1;
        Pnl.Width  := FThumbWidth + 4;
        Pnl.Height := FThumbHeight + 4;
        Pnl.BevelOuter := bvNone;
        Pnl.Color := clBtnFace;
        Pnl.Cursor := crHandPoint;
        Pnl.Tag := Index;
        Pnl.OnClick := ThumbnailClick;
        Pnl.AlignWithMargins := True;
        Pnl.Margins.SetBounds(PADDING2, PADDING2, PADDING2, PADDING2);

        Img := TImage.Create(Self);
        Img.Parent := Pnl;
        Img.Align := alClient;
        Img.Stretch := False;
        Img.Proportional := False;
        Img.Center := True;
        Img.Cursor := crHandPoint;
        Img.OnClick := ThumbnailClick;
        Img.Tag := NativeInt(Pnl);

        Img.Picture.Bitmap.Assign(ThumbBmp);

      finally
        WIC.Free;
        ThumbBmp.Free;
      end;
    end);
end;

procedure TSGLMainFormHelper.UpdateThumbnailsUI;
var
  ThumbWidth: Integer;
  i: Integer;
  ValidPanelFound: Boolean;
  TotalWidth: Integer;
begin
  if FClosing or (csDestroying in ComponentState) then Exit;

  if Assigned(FSelectedPanel) and (FSelectedPanel.Parent = nil) then
    FSelectedPanel := nil;

  ThumbWidth := FThumbWidth + 4 + (PADDING2 * 2);

  // Вычисляем общую ширину на основе реального количества панелей
  TotalWidth := FlowPanel1.ControlCount * ThumbWidth + PADDING2;

  // Добавляем небольшой запас (30 пикселей), чтобы последняя миниатюра
  // не прилипала к правому краю и была видна полностью
  FlowPanel1.Width := TotalWidth + 20;

  ScrollBox2.HorzScrollBar.Range := FlowPanel1.Width;

  // Принудительно обновляем положение прокрутки после изменения диапазона
  ScrollBox2.HorzScrollBar.Position := 0;

  // Убеждаемся, что FlowPanel1 не обрезает содержимое
  FlowPanel1.Invalidate;

  // Выделяем и синхронизируем первую миниатюру
  if (FlowPanel1.ControlCount > 0) and (FSelectedPanel = nil) then
  begin
    ValidPanelFound := False;
    for i := 0 to FlowPanel1.ControlCount - 1 do
    begin
      if (FlowPanel1.Controls[i] is TPanel) and
         (TPanel(FlowPanel1.Controls[i]).ControlCount > 0) then
      begin
        ImgCurIndex := i;
        HighlightSelected(TPanel(FlowPanel1.Controls[i]));
        ValidPanelFound := True;
        Break;
      end;
    end;

    if ValidPanelFound then
    begin
      // Добавляем небольшую задержку перед прокруткой к первому элементу
      PostMessage(Handle, WM_USER + 100, 0, 0);
    end;
  end;
end;

procedure TSGLMainFormHelper.SyncThumbnailWithCurrentIndex;
var
  Pnl: TPanel;
  ThumbWidth: Integer;
  TargetPos: Integer;
  VisibleWidth: Integer;
begin
  if (ImgCurIndex < 0) or (ImgCurIndex >= FlowPanel1.ControlCount) then
    Exit;

  if not (FlowPanel1.Controls[ImgCurIndex] is TPanel) then
    Exit;

  Pnl := TPanel(FlowPanel1.Controls[ImgCurIndex]);

  // Выделяем выбранную миниатюру
  HighlightSelected(Pnl);

  // Прокручиваем галерею так, чтобы миниатюра была примерно по центру
  ThumbWidth := FThumbWidth + 8 + (PADDING2 * 2);
  VisibleWidth := ScrollBox2.ClientWidth;

  TargetPos := ImgCurIndex * ThumbWidth - (VisibleWidth div 2) + (ThumbWidth div 2);

  // Ограничиваем позицию прокрутки
  if TargetPos < 0 then
    TargetPos := 0;
  if TargetPos > ScrollBox2.HorzScrollBar.Range - VisibleWidth then
    TargetPos := ScrollBox2.HorzScrollBar.Range - VisibleWidth;

  ScrollBox2.HorzScrollBar.Position := TargetPos;
end;

procedure TSGLMainFormHelper.ShowFirstImageAsync;
begin
  if Length(FAllImageFiles) = 0 then Exit;

  // Отменяем предыдущую загрузку полного фото (если была)
  FFullImageCancel := True;

  var Th := TThread.CreateAnonymousThread(
    procedure
    var
      WIC: TWICImage;
      Bmp: TBitmap;
    begin
      // Небольшая задержка чтобы не грузить если сразу кликают дальше
      Sleep(30);
      if FThumbnailCancel or FClosing then Exit;

      Bmp := nil;
      try
        WIC := TWICImage.Create;
        try
          WIC.LoadFromFile(FAllImageFiles[0]);
          Bmp := TBitmap.Create;
          Bmp.Assign(WIC);
        finally
          WIC.Free;
        end;
      except
        FreeAndNil(Bmp);
        Exit;
      end;

      TThread.Queue(nil,
        procedure
        begin
          if FClosing or (csDestroying in ComponentState) then
          begin
            Bmp.Free;
            Exit;
          end;
          ScreenShotImage.Picture.Bitmap.Assign(Bmp);
          Bmp.Free;
          ImgCurIndex := 0;
        end);
    end);
    Th.FreeOnTerminate := True;
    Th.Start;
end;

procedure TSGLMainFormHelper.LoadFullImageAsync(const FilePath: string);
begin
  // Отменяем предыдущую загрузку
  FFullImageCancel := True;

  // Ждём завершения предыдущего потока
  if (FFullImageThread <> nil) and not FFullImageThread.Finished then
  begin
    FFullImageThread.Terminate;
    FFullImageThread.WaitFor; // без параметра - ждём бесконечно
    FreeAndNil(FFullImageThread);
  end
  else if FFullImageThread <> nil then
    FreeAndNil(FFullImageThread);

  FFullImageCancel := False;

  FFullImageThread := TThread.CreateAnonymousThread(
    procedure
    var
      WIC: TWICImage;
      Bmp: TBitmap;
      LocalPath: string;
      Generation: Integer;
    begin
      LocalPath := FilePath;
      Bmp := nil;
      Generation := FImageGeneration;

      try
        if FFullImageCancel or FClosing or TThread.CurrentThread.CheckTerminated then
          Exit;

        WIC := TWICImage.Create;
        try
          WIC.LoadFromFile(LocalPath);

          if FFullImageCancel or FClosing or TThread.CurrentThread.CheckTerminated then
            Exit;

          Bmp := TBitmap.Create;
          Bmp.Assign(WIC);
        finally
          WIC.Free;
        end;

        if FFullImageCancel or FClosing or TThread.CurrentThread.CheckTerminated or (Bmp = nil) then
          Exit;

        TThread.Queue(nil,
          procedure
          begin
            if FClosing or (csDestroying in ComponentState) then
            begin
              Bmp.Free;
              Exit;
            end;

            if not FFullImageCancel and (Generation = FImageGeneration) then
            begin
              ScreenShotImage.Picture.Bitmap.Assign(Bmp);
              if Assigned(FullScreenForm) and FullScreenForm.Showing then
                FullScreenForm.FullScreenImage.Picture.Bitmap.Assign(Bmp);
            end;

            Bmp.Free;
          end);
      except
        Bmp.Free;
      end;
    end);

  FFullImageThread.FreeOnTerminate := False;
  FFullImageThread.Start;
end;

procedure TSGLMainFormHelper.SyncThumbnailSelection;
var
  Pnl: TPanel;
begin
  if ImgCurIndex < 0 then Exit;
  if ImgCurIndex >= FlowPanel1.ControlCount then Exit;
  if not (FlowPanel1.Controls[ImgCurIndex] is TPanel) then Exit;

  if FlowPanel1.Controls[ImgCurIndex] is TPanel then
  begin
    Pnl := TPanel(FlowPanel1.Controls[ImgCurIndex]);
    HighlightSelected(Pnl);

    // Прокручиваем к выбранной миниатюре
    var ThumbWidth := FThumbWidth + 8 + (PADDING2 * 2);
    var ScrollPos := (ImgCurIndex * ThumbWidth) - (ScrollBox2.ClientWidth div 2) + (ThumbWidth div 2);

    if ScrollPos < 0 then ScrollPos := 0;
    if ScrollPos > ScrollBox2.HorzScrollBar.Range - ScrollBox2.ClientWidth then
      ScrollPos := ScrollBox2.HorzScrollBar.Range - ScrollBox2.ClientWidth;

    ScrollBox2.HorzScrollBar.Position := ScrollPos;
  end;
end;

procedure TSGLMainFormHelper.ResizeThumbnail(Pnl: TPanel; const FilePath: string);
var
  Img: TImage;
  WIC: TWICImage;
  ThumbBmp: TBitmap;
  ScaleW, ScaleH: Double;
  NewWidth, NewHeight, OffsetX, OffsetY: Integer;
  DstRect: TRect;
begin
  if (Pnl = nil) or (Pnl.ControlCount = 0) then Exit;
  if not (Pnl.Controls[0] is TImage) then Exit;
  if not TFile.Exists(FilePath) then Exit;

  Img := TImage(Pnl.Controls[0]);

  Pnl.Width  := FThumbWidth + 4;
  Pnl.Height := FThumbHeight + 4;

  ThumbBmp := TBitmap.Create;
  WIC := TWICImage.Create;
  try
    WIC.LoadFromFile(FilePath);
    if WIC.Empty then Exit;

    ThumbBmp.PixelFormat := pf32bit;
    ThumbBmp.SetSize(FThumbWidth, FThumbHeight);
    ThumbBmp.AlphaFormat := afIgnored {включение ALFA afDefined};

    ThumbBmp.Canvas.Brush.Color := RGB(30, 30, 35);
    ThumbBmp.Canvas.FillRect(Rect(0, 0, FThumbWidth, FThumbHeight));

    SetStretchBltMode(ThumbBmp.Canvas.Handle, HALFTONE);

    // ========== Та же логика ==========
    ScaleW := FThumbWidth / WIC.Width;
    ScaleH := FThumbHeight / WIC.Height;

    if (ScaleW > 1) and (ScaleH > 1) then
    begin
      NewWidth  := WIC.Width;
      NewHeight := WIC.Height;
    end
    else
    begin
      if ScaleW < ScaleH then
      begin
        NewWidth  := FThumbWidth;
        NewHeight := Round(WIC.Height * ScaleW);
      end
      else
      begin
        NewHeight := FThumbHeight;
        NewWidth  := Round(WIC.Width * ScaleH);
      end;
    end;

    OffsetX := (FThumbWidth  - NewWidth)  div 2;
    OffsetY := (FThumbHeight - NewHeight) div 2;

    DstRect := Rect(OffsetX, OffsetY, OffsetX + NewWidth, OffsetY + NewHeight);

    ThumbBmp.Canvas.StretchDraw(DstRect, WIC);
    Img.Picture.Bitmap.Assign(ThumbBmp);

  finally
    WIC.Free;
    ThumbBmp.Free;
  end;
end;

// Бинарный кэш для спискок игр
// Возвращает True если кэш существует и все XML не изменились с момента его создания
function TSGLMainFormHelper.IsCacheValid(const CacheFile, XMLDir: string): Boolean;
var
  CacheAge: TDateTime;
  XMLFiles: TStringDynArray;
  F: string;
  S: TFileStream;
  Ver: Word;
  SavedCount, i: Integer;
  SavedNames: TStringList;
  function ReadStr: string;
  var B: TBytes; Len: Word;
  begin
    S.ReadBuffer(Len, SizeOf(Len));
    SetLength(B, Len);
    if Len > 0 then S.ReadBuffer(B[0], Len);
    Result := TEncoding.UTF8.GetString(B);
  end;
begin
  Result := False;
  if not FileExists(CacheFile) then Exit;

  XMLFiles := TDirectory.GetFiles(XMLDir, '*.xml', TSearchOption.soTopDirectoryOnly);
  if Length(XMLFiles) = 0 then Exit;

  // 1. Проверка дат — любой XML новее кэша → пересоздаём
  CacheAge := TFile.GetLastWriteTime(CacheFile);
  for F in XMLFiles do
    if TFile.GetLastWriteTime(F) > CacheAge then Exit;

  // 2. Проверка списка файлов — считываем сохранённые имена из кэша
  SavedNames := TStringList.Create;
  try
    try
      S := TFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
      try
        S.ReadBuffer(Ver, SizeOf(Ver));
        if Ver <> CACHE_VERSION then Exit;

        S.ReadBuffer(SavedCount, SizeOf(SavedCount));
        for i := 0 to SavedCount - 1 do
          SavedNames.Add(LowerCase(ReadStr));
      finally
        S.Free;
      end;
    except
      Exit; // битый кэш
    end;

    // Разное количество → точно изменилось
    if SavedCount <> Length(XMLFiles) then Exit;

    // Проверяем что каждый текущий XML был в кэше
    for F in XMLFiles do
      if SavedNames.IndexOf(LowerCase(ExtractFileName(F))) < 0 then
        Exit;

  finally
    SavedNames.Free;
  end;

  Result := True;
end;

// Сохраняем FGameData (без IsInstalled) в бинарный файл
procedure TSGLMainFormHelper.SaveGameCache(const CacheFile: string;
  const XMLFiles: TStringDynArray);
var
  S: TFileStream;
  Count, i: Integer;
  FileCount: Integer;
  procedure WriteStr(const V: string);
  var B: TBytes; Len: Word;
  begin
    B := TEncoding.UTF8.GetBytes(V);
    Len := Length(B);
    S.WriteBuffer(Len, SizeOf(Len));
    if Len > 0 then S.WriteBuffer(B[0], Len);
  end;
begin
  try
    S := TFileStream.Create(CacheFile, fmCreate);
    try
      S.WriteBuffer(CACHE_VERSION, SizeOf(CACHE_VERSION));

      // Список XML-файлов (только имена, без пути)
      FileCount := Length(XMLFiles);
      S.WriteBuffer(FileCount, SizeOf(FileCount));
      for i := 0 to FileCount - 1 do
        WriteStr(ExtractFileName(XMLFiles[i]));

      // Данные игр
      Count := FActualGameCount;
      S.WriteBuffer(Count, SizeOf(Count));
      for i := 0 to Count - 1 do
      begin
        WriteStr(FGameData[i].GameName);
        WriteStr(FGameData[i].ApplicationPath);
        WriteStr(FGameData[i].Platforms);
        S.WriteBuffer(FGameData[i].ReleaseYear, SizeOf(SmallInt));
        WriteStr(FGameData[i].Developer);
        WriteStr(FGameData[i].Publisher);
        WriteStr(FGameData[i].Genre);
        WriteStr(FGameData[i].Series);
        WriteStr(FGameData[i].Notes);
        WriteStr(FGameData[i].Manual);
        WriteStr(FGameData[i].ConfigurationPath);
        WriteStr(FGameData[i].RootFolder);
        WriteStr(FGameData[i].ID);
        WriteStr(FGameData[i].CommandLine);
        WriteStr(FGameData[i].PlayMode);
        WriteStr(FGameData[i].Source);
        WriteStr(FGameData[i].ConfigurationCommandLine);
        WriteStr(FGameData[i].Emulator);
        S.WriteBuffer(FGameData[i].Favorite, SizeOf(Boolean));
        S.WriteBuffer(FGameData[i].StarRating, SizeOf(Integer));
        WriteStr(FGameData[i].Rating);
        S.WriteBuffer(FGameData[i].MaxPlayers, SizeOf(Integer));
      end;
    finally
      S.Free;
    end;
  except
    if FileExists(CacheFile) then
      TFile.Delete(CacheFile);
  end;
end;

// Загружаем FGameData из бинарного файла. Возвращает False если кэш повреждён
function TSGLMainFormHelper.LoadGameCache(const CacheFile: string): Boolean;
var
  S: TFileStream;
  Count, i: Integer;
  Ver: Word;
  SkipCount: Integer;
  function ReadStr: string;
  var B: TBytes; Len: Word;
  begin
    S.ReadBuffer(Len, SizeOf(Len));
    SetLength(B, Len);
    if Len > 0 then S.ReadBuffer(B[0], Len);
    Result := TEncoding.UTF8.GetString(B);
  end;
  procedure SkipStr;
  var B: TBytes; Len: Word;
  begin
    S.ReadBuffer(Len, SizeOf(Len));
    SetLength(B, Len);
    if Len > 0 then S.ReadBuffer(B[0], Len);
  end;
begin
  Result := False;
  try
    S := TFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
    try
      S.ReadBuffer(Ver, SizeOf(Ver));
      if Ver <> CACHE_VERSION then Exit;

      // Пропускаем блок XML-имён
      S.ReadBuffer(SkipCount, SizeOf(SkipCount));
      for i := 0 to SkipCount - 1 do SkipStr;

      S.ReadBuffer(Count, SizeOf(Count));
      if Count <= 0 then Exit;

      FActualGameCount := 0;
      SetLength(FGameData, Count);

      for i := 0 to Count - 1 do
      begin
        FGameData[i].GameName          := ReadStr;
        FGameData[i].ApplicationPath   := ReadStr;
        FGameData[i].Platforms         := ReadStr;
        S.ReadBuffer(FGameData[i].ReleaseYear, SizeOf(SmallInt));
        FGameData[i].Developer         := ReadStr;
        FGameData[i].Publisher         := ReadStr;
        FGameData[i].Genre             := ReadStr;
        FGameData[i].Series            := ReadStr;
        FGameData[i].Notes             := ReadStr;
        FGameData[i].Manual            := ReadStr;
        FGameData[i].ConfigurationPath := ReadStr;
        FGameData[i].RootFolder        := ReadStr;
        FGameData[i].ID                := ReadStr;
        FGameData[i].CommandLine       := ReadStr;
        FGameData[i].PlayMode          := ReadStr;
        FGameData[i].Source            := ReadStr;
        FGameData[i].ConfigurationCommandLine := ReadStr;
        FGameData[i].Emulator          := ReadStr;
        S.ReadBuffer(FGameData[i].Favorite, SizeOf(Boolean));
        S.ReadBuffer(FGameData[i].StarRating, SizeOf(Integer));
        FGameData[i].Rating            := ReadStr;
        S.ReadBuffer(FGameData[i].MaxPlayers, SizeOf(Integer));
      end;
      FActualGameCount := Count;
      Result := True;
    finally
      S.Free;
    end;
  except
    Result := False;
    if FileExists(CacheFile) then
      TFile.Delete(CacheFile);
  end;
end;

// Для фильтра по платформам
//-----------------------------------------------------------------------------
procedure TSGLMainFormHelper.RefreshPlatformFilterMenu;
var
  i: Integer;
  SL: TStringList;
  MenuItem: TMenuItem;
  CheckItem: TMenuItem;
  CurrentTab: string;
  SelectedPlatforms: TStringList;
begin
  pmPlatformFilter.Items.Clear;

  CurrentTab := TabView1.Tabs[TabView1.TabIndex].Caption;

  // Разрешаем для All, Installed и Favorites
  if not (SameText(CurrentTab, 'All') or
          SameText(CurrentTab, 'Installed') or
          SameText(CurrentTab, 'Favorites')) then
    Exit;

  // Выбираем правильный список в зависимости от вкладки
  if SameText(CurrentTab, 'All') then
    SelectedPlatforms := FSelectedPlatformsAll
  else if SameText(CurrentTab, 'Installed') then
    SelectedPlatforms := FSelectedPlatformsInstalled
  else if SameText(CurrentTab, 'Favorites') then
    SelectedPlatforms := FSelectedPlatformsFavorites
  else
    Exit; // На вкладках платформ не показываем меню

  SL := TStringList.Create;
  try
    SL.Sorted := True;
    SL.Duplicates := dupIgnore;

    for i := 0 to High(FGameData) do
      if FGameData[i].Platforms <> '' then
        SL.Add(FGameData[i].Platforms);

    // Заголовок с названием вкладки
    MenuItem := TMenuItem.Create(pmPlatformFilter);
    MenuItem.Caption := 'Filter by Platform (' + CurrentTab + ')';
    MenuItem.Enabled := False;
    pmPlatformFilter.Items.Add(MenuItem);

    // Разделитель
    MenuItem := TMenuItem.Create(pmPlatformFilter);
    MenuItem.Caption := '-';
    pmPlatformFilter.Items.Add(MenuItem);

    // Чекбоксы
    for i := 0 to SL.Count - 1 do
    begin
      CheckItem := TMenuItem.Create(pmPlatformFilter);
      CheckItem.Caption := SL[i];
      CheckItem.Hint := SL[i];
      CheckItem.AutoCheck := False;
      CheckItem.Checked := SelectedPlatforms.IndexOf(SL[i]) >= 0;
      CheckItem.OnClick := PlatformFilterMenuClick;
      pmPlatformFilter.Items.Add(CheckItem);
    end;

    // Разделитель
    MenuItem := TMenuItem.Create(pmPlatformFilter);
    MenuItem.Caption := '-';
    pmPlatformFilter.Items.Add(MenuItem);

    // Кнопки внизу
    MenuItem := TMenuItem.Create(pmPlatformFilter);
    MenuItem.Caption := 'Load saved';
    MenuItem.Tag := 1;
    MenuItem.OnClick := PlatformFilterMenuClick;
    pmPlatformFilter.Items.Add(MenuItem);

    MenuItem := TMenuItem.Create(pmPlatformFilter);
    MenuItem.Caption := 'Clear All';
    MenuItem.Tag := 2;
    MenuItem.OnClick := PlatformFilterMenuClick;
    pmPlatformFilter.Items.Add(MenuItem);

  finally
    SL.Free;
  end;
end;

procedure TSGLMainFormHelper.PlatformFilterMenuClick(Sender: TObject);
var
  i: Integer;
  Item: TMenuItem;
  PlatformName: string;
  CurrentTab: string;
  SelectedPlatforms: TStringList;
  ActiveFlag: ^Boolean; // Указатель на флаг активности
begin
  Item := Sender as TMenuItem;
  CurrentTab := TabView1.Tabs[TabView1.TabIndex].Caption;

  // Выбираем правильный список в зависимости от вкладки
  if SameText(CurrentTab, 'All') then
  begin
    SelectedPlatforms := FSelectedPlatformsAll;
    ActiveFlag := @FPlatformFilterActiveAll;
  end
  else if SameText(CurrentTab, 'Installed') then
  begin
    SelectedPlatforms := FSelectedPlatformsInstalled;
    ActiveFlag := @FPlatformFilterActiveInstalled;
  end
  else if SameText(CurrentTab, 'Favorites') then
  begin
    SelectedPlatforms := FSelectedPlatformsFavorites;
    ActiveFlag := @FPlatformFilterActiveFavorites;
  end
  else
    Exit;

  if Item.Tag = 1 then // Load from INI
  begin
    LoadPlatformFilterSettings; // сама обновит FSelectedPlatformsAll/Installed и Active-флаги

    // Синхронизируем чекбоксы в меню с загруженными данными
    for i := 0 to pmPlatformFilter.Items.Count - 1 do
      if pmPlatformFilter.Items[i].Hint <> '' then
        pmPlatformFilter.Items[i].Checked :=
          SelectedPlatforms.IndexOf(pmPlatformFilter.Items[i].Hint) >= 0;
  end
  else if Item.Tag = 2 then // Clear All
  begin
    SelectedPlatforms.Clear;
    for i := 0 to pmPlatformFilter.Items.Count - 1 do
      if pmPlatformFilter.Items[i].Hint <> '' then
        pmPlatformFilter.Items[i].Checked := False;
    ActiveFlag^ := False;
  end
  else // обычный чекбокс
  begin
    PlatformName := Item.Hint;
    if PlatformName = '' then Exit;

    Item.Checked := not Item.Checked;

    if Item.Checked then
    begin
      if SelectedPlatforms.IndexOf(PlatformName) < 0 then
        SelectedPlatforms.Add(PlatformName);
    end
    else
      SelectedPlatforms.Delete(SelectedPlatforms.IndexOf(PlatformName));

    ActiveFlag^ := SelectedPlatforms.Count > 0;
  end;

  // Сохраняем настройки (кроме Clear All - чтобы можно было восстановить через Load from INI)
  if Item.Tag <> 2 then
  begin
   // Сохраняем настройки
   FConfig.WriteString('SGAllSettings', 'PlatformFilter_All', FSelectedPlatformsAll.CommaText);
   FConfig.WriteString('SGAllSettings', 'PlatformFilter_Installed', FSelectedPlatformsInstalled.CommaText);
   FConfig.WriteString('SGAllSettings', 'PlatformFilter_Favorites', FSelectedPlatformsFavorites.CommaText);
   FConfig.UpdateFile;
  end;

  // Применяем фильтр
  FillFilterValues();
  ApplyFilters;
  UpdateGenreSeriesComboForCurrentPlatform;
  AutoSizeListViewColumns;
end;

procedure TSGLMainFormHelper.LoadPlatformFilterSettings;
var
  PlatformsStr: string;
begin
  if not Assigned(FSelectedPlatformsAll) then Exit;

  // All
  PlatformsStr := FConfig.ReadString('SGAllSettings', 'PlatformFilter_All', '');
  if PlatformsStr <> '' then
  begin
    FSelectedPlatformsAll.CommaText := PlatformsStr;
    FPlatformFilterActiveAll := FSelectedPlatformsAll.Count > 0;
  end
  else
    FPlatformFilterActiveAll := False;

  // Installed
  PlatformsStr := FConfig.ReadString('SGAllSettings', 'PlatformFilter_Installed', '');
  if PlatformsStr <> '' then
  begin
    FSelectedPlatformsInstalled.CommaText := PlatformsStr;
    FPlatformFilterActiveInstalled := FSelectedPlatformsInstalled.Count > 0;
  end
  else
    FPlatformFilterActiveInstalled := False;

  // Favorites — ← НОВОЕ
  PlatformsStr := FConfig.ReadString('SGAllSettings', 'PlatformFilter_Favorites', '');
  if PlatformsStr <> '' then
  begin
    FSelectedPlatformsFavorites.CommaText := PlatformsStr;
    FPlatformFilterActiveFavorites := FSelectedPlatformsFavorites.Count > 0;
  end
  else
    FPlatformFilterActiveFavorites := False;
end;

// Избранные
//-----------------------------------------------------------------------------
function TSGLMainFormHelper.IsFavorite(const GameID: string): Boolean;
begin
  Result := (GameID <> '') and Assigned(FFavoriteIDs) and FFavoriteIDs.ContainsKey(GameID);
end;

procedure TSGLMainFormHelper.ToggleFavorite(const GameID: string);
var
  NewState: Boolean;
begin
  if GameID = '' then Exit;

  NewState := not IsFavorite(GameID);
  FConfig.WriteBool('Favorites', GameID, NewState);
  FConfig.UpdateFile;

  if Assigned(FFavoriteIDs) then
  begin
    if NewState then
      FFavoriteIDs.AddOrSetValue(GameID, True)
    else
      FFavoriteIDs.Remove(GameID);
  end;
end;

procedure TSGLMainFormHelper.UpdateFavoritesMenuItem;
var
  RealIndex: Integer;
begin
  if not Assigned(AddtoFavoritesMenuItem) then Exit;
  if ListView1.ItemIndex < 0 then
  begin
    AddtoFavoritesMenuItem.Visible := False;
    Exit;
  end;

  RealIndex := FFilteredIndices[ListView1.ItemIndex];

  if IsFavorite(FGameData[RealIndex].ID) then
    AddtoFavoritesMenuItem.Caption := 'Remove from Favorites'
  else
    AddtoFavoritesMenuItem.Caption := 'Add to Favorites';

  AddtoFavoritesMenuItem.Visible := True;
end;

// Загружает набор ID избранных игр из FConfig в память (один раз при старте).
// Дальше IsFavorite/ToggleFavorite работают только с этим кэшем, без обращений к INI на чтение.
procedure TSGLMainFormHelper.LoadFavoritesFromConfig;
var
  Keys: TStringList;
  i: Integer;
begin
  if not Assigned(FFavoriteIDs) then Exit;
  FFavoriteIDs.Clear;

  Keys := TStringList.Create;
  try
    FConfig.ReadSection('Favorites', Keys);
    for i := 0 to Keys.Count - 1 do
      if FConfig.ReadBool('Favorites', Keys[i], False) then
        FFavoriteIDs.AddOrSetValue(Keys[i], True);
  finally
    Keys.Free;
  end;
end;

procedure TSGLMainFormHelper.RemoveFilteredIndexFromView(ItemIndex: Integer);
var
  i, NewCount: Integer;
  SelectedPlatform: string;
begin
  if (ItemIndex < 0) or (ItemIndex >= Length(FFilteredIndices)) then Exit;

  SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(False), 0);
  try
    for i := ItemIndex to High(FFilteredIndices) - 1 do
      FFilteredIndices[i] := FFilteredIndices[i + 1];

    NewCount := Length(FFilteredIndices) - 1;
    SetLength(FFilteredIndices, NewCount);
    ListView1.Items.Count := NewCount;

    if NewCount > 0 then
    begin
      if ItemIndex >= NewCount then
        ItemIndex := NewCount - 1;
      ListView1.ItemIndex := ItemIndex;
      ListView1.Selected := ListView1.Items[ItemIndex];
      ShowGameByIndex(ItemIndex);
    end
    else
      ClearGameInfo;

    if TabView1.TabIndex >= 0 then
      SelectedPlatform := TabView1.Tabs[TabView1.TabIndex].Caption
    else
      SelectedPlatform := '';

    Caption := Format('%s %d', [SelectedPlatform + ' - ', NewCount]);
    if Length(FGameData) <> NewCount then
      Caption := Caption + Format(' / %d', [Length(FGameData)]);
    TrayIcon.Hint := Caption;
  finally
    SendMessage(ListView1.Handle, WM_SETREDRAW, WPARAM(True), 0);
    ListView1.Invalidate;
  end;
end;

// Загрузка торрентов
//------------------------------------------------------------------------------
//  Функция чтобы узнать первая папка в строке (для загрузки через aria)
function TSGLMainFormHelper.IsExoFirstFolder(const Path: string): Boolean;
var
  P: Integer;
begin
  P := Pos('\', Path);
  if P > 0 then
    Result := SameText(Copy(Path, 1, P - 1), 'eXo')
  else
    Result := SameText(Path, 'eXo');
end;

function TSGLMainFormHelper.GetExoFolderName(const FullPath: string; const Del: Char): string;
var
  PathParts: TStringList;
  i: Integer;
  Found: Boolean;
begin
  Result := '';
  PathParts := TStringList.Create;
  try
    PathParts.Delimiter := Del;
    PathParts.StrictDelimiter := True;
    PathParts.DelimitedText := FullPath;
    Found := False;
    for i := 0 to PathParts.Count - 1 do
    begin
      if SameText(PathParts[i], 'eXo') then
      begin
        Found := True;
        Continue; // пропускаем саму папку 'eXo'
      end;
      if Found then
      begin
        if Result = '' then
          Result := PathParts[i]
        else
          Result := Result + Del + PathParts[i];
      end;
    end;
  finally
    PathParts.Free;
  end;
end;

function TSGLMainFormHelper.GetExoFolderNamewithYear(const FullPath: string; const Del: Char; const Year: string): string;
var
  BasePath: string;
  FirstPart: string;
  DelPos: Integer;
begin
  BasePath := GetExoFolderName(FullPath, Del);
  if BasePath = '' then
    Exit('');

  // Извлекаем первую часть (первую папку после 'eXo')
  DelPos := Pos(Del, BasePath);
  if DelPos > 0 then
    FirstPart := Copy(BasePath, 1, DelPos - 1)
  else
    FirstPart := BasePath;

  if SameText(FirstPart, 'eXoWin9x') then
  begin
    // Для eXoWin9x вставляем год сразу после FirstPart,
    // остаток пути (если есть) переносим за годом.
    if DelPos > 0 then
      Result := FirstPart + Del + Year + Del + Copy(BasePath, DelPos + 1, MaxInt)
    else
      Result := FirstPart + Del + Year;
  end
  else
    Result := BasePath; // Для остальных платформ возвращаем полный путь после eXo
end;

procedure TSGLMainFormHelper.Aria2Download(Language: String);
var
  AppPath, CmdLine, FullPath, ExoFolder, YearStr: string;
  Game: TGameData;
  TorrentFile, SaveDir, FinalDir, FileInTorrent, ZIPFile, isWin9x, isWin9xTorrent: string;
  TorrentIdent, TorrentLine: string;
  TorrentParts: TStringList;
begin
  if ListView1.ItemIndex = -1 then Exit;

  // 1. Данные выбранной игры — берём поля из уже полученной записи, без повторного индексирования
  Game := FGameData[FFilteredIndices[ListView1.ItemIndex]];
  AppPath := Game.ApplicationPath;
  CmdLine := Game.CommandLine;
  FullPath := TPath.Combine(LaunchBoxDir, AppPath);

  // 2. Папка eXo и год вычисляются один раз и переиспользуются
  ExoFolder := GetExoFolderName(FullPath, '\');
  YearStr := IntToStr(Game.ReleaseYear);

  ZIPFile := GetExecPath + IncludeTrailingPathDelimiter('eXo') +
               IncludeTrailingPathDelimiter(ExoFolder) +
               ChangeFileExt(ExtractFileName(FullPath), '') + '.zip';

  TorrentParts := TStringList.Create;
  try
    TorrentParts.Delimiter := '|';
    TorrentParts.StrictDelimiter := True;
    TorrentParts.DelimitedText := FTorrentConfig.ReadString(Game.Platforms, Language, '');

    if TorrentParts.Count > 0 then
      TorrentFile := GetExecPath + 'SGLauncher\torrents\' + TorrentParts[0];

    // Третья часть (SaveDir) — конечная папка установки игры
    if TorrentParts.Count > 2 then
     begin
      isWin9x := GetExoFolderNamewithYear(TorrentParts[2], '\', YearStr);
      isWin9xTorrent := isWin9x;
      FinalDir := GetExecPath + IncludeTrailingPathDelimiter('eXo') + StringReplace(IncludeTrailingPathDelimiter(isWin9x), '/', '\', [rfReplaceAll]);
      FileInTorrent := 'eXo/' + StringReplace(isWin9xTorrent,'\', '/', [rfReplaceAll]) + '/' + ChangeFileExt(ExtractFileName(FullPath), '') + '.zip';
     end;

  finally
    TorrentParts.Free;
  end;

  // 4. Качаем торрентом вместо запуска
  SaveDir := GetExecPath + IncludeTrailingPathDelimiter('SGLauncher\temp') + ChangeFileExt(ExtractFileName(FullPath), '');
  TAria2Thread.Create(TorrentFile, SaveDir, FinalDir, FileInTorrent, Game.RootFolder, '');
end;

// Возвращает полный путь к ZIP‑архиву для указанной игры и языка
function TSGLMainFormHelper.GetZipPathForLanguage(const G: TGameData; const Language: string): string;
var
  TorrentParts: TStringList;
  PathInTorrent, YearStr, isWin9x: string;
begin
  Result := '';
  TorrentParts := TStringList.Create;
  try
    TorrentParts.Delimiter := '|';
    TorrentParts.StrictDelimiter := True;
    TorrentParts.DelimitedText := SGLMainForm.FTorrentConfig.ReadString(G.Platforms, Language, '');
    if TorrentParts.Count < 3 then Exit;

    PathInTorrent := TorrentParts[2];
    YearStr := IntToStr(G.ReleaseYear);
    isWin9x := GetExoFolderNamewithYear(PathInTorrent, '\', YearStr);
    Result := GetExecPath + 'eXo\' +
              StringReplace(isWin9x, '/', '\', [rfReplaceAll]) + '\' +
              ChangeFileExt(ExtractFileName(G.ApplicationPath), '') + '.zip';
  finally
    TorrentParts.Free;
  end;
end;

function TSGLMainFormHelper.TorrentFileExists(const G: TGameData; const Language: string): Boolean;
var
  Line: string;
  TorrentParts: TStringList;
  TorrentPath: string;
begin
  Result := False;
  Line := FTorrentConfig.ReadString(G.Platforms, Language, '');
  if Line = '' then Exit;
  TorrentParts := TStringList.Create;
  try
    TorrentParts.Delimiter := '|';
    TorrentParts.StrictDelimiter := True;
    TorrentParts.DelimitedText := Line;
    if TorrentParts.Count = 0 then Exit;
    TorrentPath := GetExecPath + 'SGLauncher\torrents\' + TorrentParts[0];
    Result := FileExists(TorrentPath);
  finally
  TorrentParts.Free;
  end;
end;

function TSGLMainFormHelper.IsGameFolderExists(const G: TGameData; const Language: string): Boolean;
var
  Line, ReadPath, GameName: string;
  TorrentParts: TStringList;
begin
  Result := False;
  if (G.Platforms = '') or (Language = '') then Exit;

  Line := FTorrentConfig.ReadString(G.Platforms, Language, '');
  if Line = '' then Exit;

  TorrentParts := TStringList.Create;
  try
    TorrentParts.Delimiter := '|';
    TorrentParts.StrictDelimiter := True;
    TorrentParts.DelimitedText := Line;
    if TorrentParts.Count < 2 then Exit; // нужны как минимум два поля

    ReadPath := TorrentParts[1]; // read game location (второе поле)

    // Имя игры (папка) без расширения
    GameName := ExtractFileName(ExcludeTrailingPathDelimiter(ExtractFilePath(G.ApplicationPath)))+'\'+ExtractFileName(G.ApplicationPath);
    if GameName = '' then Exit;

    // Полный путь к папке игры
    var FullPath := GetExecPath + ReadPath + '\' + GameName;
            //DirectoryExists(FullPath) -> without "+'\'+ExtractFileName(G.ApplicationPath)"
    Result := FileExists(FullPath);
  finally
    TorrentParts.Free;
  end;
end;

procedure TSGLMainFormHelper.RequestHoverImage(RealIndex: Integer);
var
  GameID: string;
begin
  if (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;

  GameID := FGameData[RealIndex].ID;
  if GameID = '' then
    GameID := '#' + IntToStr(RealIndex);

  FHoverLock.Enter;
  try
    if GameID = FHoverQueuedID then Exit;
    FHoverQueuedID     := GameID;
    FHoverPendingIndex := RealIndex;
    FHoverEvent.SetEvent;
  finally
    FHoverLock.Leave;
  end;
end;

function TSGLMainFormHelper.GetHoverQueuedID: string;
begin
  FHoverLock.Enter;
  try
    Result := FHoverQueuedID;
  finally
    FHoverLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.StartHoverLoadThread;
begin
  FHoverLoadThread := TThread.CreateAnonymousThread(HoverLoadThreadProc);
  FHoverLoadThread.FreeOnTerminate := False;
  FHoverLoadThread.Start;
end;

procedure TSGLMainFormHelper.HoverLoadThreadProc;
var
  RealIndex: Integer;
begin
  CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    while not (TThread.CurrentThread.CheckTerminated or FClosing) do
    begin
      if FHoverEvent.WaitFor(200) <> wrSignaled then Continue;
      if TThread.CurrentThread.CheckTerminated or FClosing then Break;

      // Берём самый свежий запрос; если во время ProcessHoverRequest
      // придёт новый — цикл сразу подхватит его без лишнего ожидания
      repeat
        RealIndex := -1;
        FHoverLock.Enter;
        try
          RealIndex := FHoverPendingIndex;
          FHoverPendingIndex := -1;
          FHoverEvent.ResetEvent;
        finally
          FHoverLock.Leave;
        end;

        if RealIndex >= 0 then
          ProcessHoverRequest(RealIndex);
      until (FHoverPendingIndex < 0) or
            TThread.CurrentThread.CheckTerminated or FClosing;
    end;
  finally
    CoUninitialize;
  end;
end;

procedure TSGLMainFormHelper.ProcessHoverRequest(RealIndex: Integer);
var
  LocalPlatform, LocalGameName, LocalReleaseDate, LocalID, LocalForceName: string;
  LocalImgList: TStringList;
  FoundPath: string;
  Bmp: TBitmap;
begin
  if FClosing then Exit;
  if (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;

  LocalPlatform    := FGameData[RealIndex].Platforms;
  LocalGameName    := FGameData[RealIndex].GameName;
  LocalReleaseDate := IntToStr(FGameData[RealIndex].ReleaseYear);
  LocalID := FGameData[RealIndex].ID;
  if LocalID = '' then
    LocalID := '#' + IntToStr(RealIndex);

  if LocalID <> GetHoverQueuedID then Exit;

  LocalForceName := '';
  if (FGameData[RealIndex].ID <> '') and Assigned(NConfig) and
     NConfig.ValueExists(LocalPlatform, FGameData[RealIndex].ID) then
    LocalForceName := Trim(NConfig.ReadString(LocalPlatform, FGameData[RealIndex].ID, ''));

  FoundPath := '';
  FHoverLock.Enter;
  try
    FHoverPathCache.TryGetValue(LocalID, FoundPath);
  finally
    FHoverLock.Leave;
  end;

  if FoundPath = '' then
  begin
    LocalImgList := TStringList.Create;
    try
      LocalImgList.Duplicates := dupIgnore;
      LocalImgList.CaseSensitive := False;
      FindGameImages(LocalPlatform, LocalGameName, LocalReleaseDate,
                     FGameData[RealIndex].ID, LocalForceName, LocalImgList);
      if LocalImgList.Count > 0 then
        FoundPath := LocalImgList[0];
    finally
      LocalImgList.Free;
    end;

    // Кэшируем сразу, даже если запрос уже устарел — повторный hover
    // по этому элементу не будет пересканировать диск
    if FoundPath = '' then
    begin
      FHoverLock.Enter;
      try
        FHoverNotFoundCache.AddOrSetValue(LocalID, Now);
      finally
        FHoverLock.Leave;
      end;
    end
    else
    begin
      // Если нашлось – удаляем из отрицательного кэша (на случай, если оно там было)
      FHoverLock.Enter;
      try
        FHoverNotFoundCache.Remove(LocalID);
        FHoverPathCache.AddOrSetValue(LocalID, FoundPath);
      finally
        FHoverLock.Leave;
      end;
    end;
  end
  else
  begin
    // Если уже было в кэше (положительный) – ничего не делаем
  end;

  if TThread.CurrentThread.CheckTerminated or FClosing then Exit;
  if LocalID <> GetHoverQueuedID then Exit;

  Bmp := nil;
  if FoundPath <> '' then
    try
      Bmp := LoadScaledHoverBitmap(FoundPath);
    except
      Bmp := nil;
    end;

  if (LocalID <> FHoverQueuedID) or TThread.CurrentThread.CheckTerminated or FClosing then
  begin
    if Assigned(Bmp) then Bmp.Free;
    Exit;
  end;

  TThread.Queue(nil,
    procedure
    begin
      if FClosing or (csDestroying in ComponentState) then
      begin
        if Assigned(Bmp) then Bmp.Free;
        Exit;
      end;

      if LocalID <> FHoverQueuedID then
      begin
        if Assigned(Bmp) then Bmp.Free;
        Exit;
      end;

      if Assigned(Bmp) and (Bmp.Width > 0) then
      begin
        FHoverBitmapID := LocalID;
        FHoverBitmap.SetSize(0, 0); // Освобождаем старый буфер перед присвоением
        FHoverBitmap.Assign(Bmp);
        Bmp.Free;
      end
      else
      begin
        if Assigned(Bmp) then Bmp.Free;
        if FHoverBitmapID = LocalID then
        begin
          FHoverBitmapID := '';
          FHoverBitmap.SetSize(0, 0);
        end;
      end;

      // Запрос больше не «в работе»
      if FHoverQueuedID = LocalID then
        FHoverQueuedID := '';

      ListView1.Invalidate;
    end);
end;

function TSGLMainFormHelper.LoadScaledHoverBitmapWIC(const FilePath: string;
  MaxSideOverride: Integer = 0): TBitmap;
var
  Factory: IWICImagingFactory;
  Decoder: IWICBitmapDecoder;
  Frame: IWICBitmapFrameDecode;
  Scaler: IWICBitmapScaler;
  Converter: IWICFormatConverter;
  SrcW, SrcH, DstW, DstH: UINT;
  MaxSide: Integer;
  Scale: Double;
  Stride: UINT;
  Pixels: TBytes;
  HR: HRESULT;
  Bmp: TBitmap;
  SrcRow, DstRow: PByte;
  y: Integer;
  WPath: WideString;      // <-- держим строку живой на время вызова
  Src: IWICBitmapSource;
  Xform: IWICBitmapSourceTransform;
  TW, TH, XStride, BPP: UINT;
  Fmt: TGUID;
  Buf: TBytes;
  Mem: IWICBitmap;
  Rct: WICRect;
begin
  Result := nil;
  if not TFile.Exists(FilePath) then Exit;

  if MaxSideOverride > 0 then
    MaxSide := MaxSideOverride
  else
  begin
    MaxSide := 0;
    if Assigned(FListItemHeightImages) then
      MaxSide := Max(FListItemHeightImages.Width, FListItemHeightImages.Height);
    if MaxSide < 80 then
      MaxSide := 256;
    MaxSide := MaxSide + 16;
  end;

  HR := CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
    IID_IWICImagingFactory, Factory);
  if Failed(HR) or not Assigned(Factory) then Exit;

  // === ФИКС: GUID_NULL вместо nil, локальная WPath вместо временной WideString ===
  WPath := FilePath;
  HR := Factory.CreateDecoderFromFilename(
    PWideChar(WPath),
    GUID_NULL,                       // было nil
    GENERIC_READ,
    WICDecodeMetadataCacheOnDemand,
    Decoder);
  if Failed(HR) then Exit;

  HR := Decoder.GetFrame(0, Frame);
  if Failed(HR) then Exit;

  HR := Frame.GetSize(SrcW, SrcH);
  if Failed(HR) or (SrcW = 0) or (SrcH = 0) then Exit;

  if (SrcW <= UINT(MaxSide)) and (SrcH <= UINT(MaxSide)) then
  begin
    DstW := SrcW;
    DstH := SrcH;
  end
  else
  begin
    Scale := Min(MaxSide / SrcW, MaxSide / SrcH);
    DstW := Max(1, Round(SrcW * Scale));
    DstH := Max(1, Round(SrcH * Scale));
  end;

  // Декодирование сразу в уменьшенном виде (JPEG: 1/2, 1/4, 1/8)
  Src := Frame;
  if (SrcW >= DstW * 2) and Supports(Frame, IWICBitmapSourceTransform, Xform) then
  begin
    TW := DstW;
    TH := DstH;
    Fmt := GUID_WICPixelFormat32bppBGRA;
    if Succeeded(Xform.GetClosestSize(TW, TH)) and
       Succeeded(Xform.GetClosestPixelFormat(Fmt)) and
       (TW >= DstW) and (TH >= DstH) and (TW < SrcW) then
    begin
      BPP := 0;
      if IsEqualGUID(Fmt, GUID_WICPixelFormat24bppBGR) then
        BPP := 3
      else if IsEqualGUID(Fmt, GUID_WICPixelFormat32bppBGRA) or
              IsEqualGUID(Fmt, GUID_WICPixelFormat32bppBGR) then
        BPP := 4;

      if BPP > 0 then
      begin
        // Область в координатах УМЕНЬШЕННОГО изображения (nil тут нельзя — var-параметр)
        Rct.X := 0;
        Rct.Y := 0;
        Rct.Width  := TW;
        Rct.Height := TH;

        XStride := (TW * BPP + 3) and not UINT(3);
        SetLength(Buf, XStride * TH);
        if Succeeded(Xform.CopyPixels(Rct, TW, TH, Fmt,
             WICBitmapTransformRotate0, XStride, Length(Buf), @Buf[0])) and
           Succeeded(Factory.CreateBitmapFromMemory(TW, TH, Fmt,
             XStride, Length(Buf), @Buf[0], Mem)) then
          Src := Mem;
      end;
    end;
  end;

  HR := Factory.CreateBitmapScaler(Scaler);
  if Failed(HR) then Exit;
  HR := Scaler.Initialize(Src, DstW, DstH, WICBitmapInterpolationModeFant);
  if Failed(HR) then Exit;

  HR := Factory.CreateFormatConverter(Converter);
  if Failed(HR) then Exit;
  HR := Converter.Initialize(Scaler, GUID_WICPixelFormat32bppPBGRA,
    WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom);
  if Failed(HR) then Exit;

  Stride := DstW * 4;
  SetLength(Pixels, Stride * DstH);
  HR := Converter.CopyPixels(nil, Stride, Length(Pixels), @Pixels[0]);
  if Failed(HR) then Exit;

  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.AlphaFormat := afPremultiplied;
    Bmp.SetSize(DstW, DstH);
    for y := 0 to DstH - 1 do
    begin
      SrcRow := @Pixels[y * Stride];
      DstRow := Bmp.ScanLine[y];
      Move(SrcRow^, DstRow^, Stride);
    end;
    Result := Bmp;
  except
    Bmp.Free;
  end;
end;

function TSGLMainFormHelper.LoadScaledHoverBitmap(const FilePath: string; MaxSideOverride: Integer = 0): TBitmap;
var
  Pic: TGraphic;
  Ext: string;
  MaxSide, SrcW, SrcH, DstW, DstH: Integer;
  Scale: Double;
begin
  Result := LoadScaledHoverBitmapWIC(FilePath, MaxSideOverride);
end;

procedure TSGLMainFormHelper.HoverDwellTimerTimer(Sender: TObject);
begin
  FHoverDwellTimer.Enabled := False;
  if FHoverDwellIndex < 0 then Exit;

  RequestHoverImage(FHoverDwellIndex);

  // Снимаем защёлку сразу — если запрос не долетит (гонка/устареет),
  // следующий repaint сможет переармировать таймер и повторить попытку
  FHoverDwellID    := '';
  FHoverDwellIndex := -1;
end;

// Эмуляторы
//------------------------------------------------------------------------------
procedure TSGLMainFormHelper.LoadEmulatorsXML;
var
  EmuFile: string;
begin
  if not Assigned(FEmuAppPaths) or
     not Assigned(FEmuCmdLines) or
     not Assigned(FEmuByPlatformDefaults) then Exit;

  FEmuAppPaths.Clear;
  FEmuCmdLines.Clear;
  FEmuByPlatformDefaults.Clear;

  EmuFile := IncludeTrailingPathDelimiter(LaunchBoxDir) + 'Data\Emulators.xml';
  if not TFile.Exists(EmuFile) then Exit;

  // --- 1. <Emulator><ID>..</ID><ApplicationPath>..</ApplicationPath></Emulator>
  ParseXMLRecords(EmuFile, 'Emulator',
    function(const GetField: TGetXMLFieldFunc): Boolean
    var
      EmuID, AppPath: string;
    begin
      EmuID   := Trim(GetField('ID'));
      AppPath := Trim(GetField('ApplicationPath'));
      if (EmuID <> '') and (AppPath <> '') then
        FEmuAppPaths.AddOrSetValue(EmuID, AppPath);
      Result := True;
    end, nil);

  // --- 2. <EmulatorPlatform>...</EmulatorPlatform>
  ParseXMLRecords(EmuFile, 'EmulatorPlatform',
    function(const GetField: TGetXMLFieldFunc): Boolean
    var
      EmuID, Platform, CmdLine, IsDefault, Key: string;
    begin
      EmuID     := Trim(GetField('Emulator'));
      Platform  := Trim(GetField('Platform'));
      CmdLine   := Trim(GetField('CommandLine'));
      IsDefault := Trim(GetField('Default'));

      if (EmuID <> '') and (Platform <> '') then
      begin
        // CommandLine для пары EmuID|Platform
        Key := EmuID + '|' + Platform;
        FEmuCmdLines.AddOrSetValue(Key, CmdLine);

        // Platform -> EmuID, если Default=true
        if SameText(IsDefault, 'true') then
          FEmuByPlatformDefaults.AddOrSetValue(Platform, EmuID);
      end;
      Result := True;
    end, nil);
end;

function ResolveGameWorkingDir(const AppPath, RootFolder: string): string;
// Разрешает рабочую папку для запуска игры через ShellOpen.
// Правила:
//   1. RootFolder пусто                 → папка ApplicationPath
//   2. RootFolder абсолютный            → как есть
//   3. RootFolder начинается с eXo      → LaunchBoxDir + RootFolder
//   4. RootFolder начинается с ..\      → папка exe + RootFolder
//   5. Иначе                            → LaunchBoxDir + RootFolder
// Возвращает нормализованный абсолютный путь или '' (тогда ShellOpen
// сам возьмёт папку файла).
 function StartsWithExo(const Path: string): Boolean;
 var
  P: Integer;
  First: string;
 begin
  P := Pos('\', Path);
  if P > 0 then
    First := Copy(Path, 1, P - 1)
  else
    First := Path;
  Result := SameText(First, 'eXo');
 end;

var
  Candidate, FullExePath, ExeDir, RF: string;
begin
  Result := '';
  RF := Trim(RootFolder);

  if AppPath <> '' then
  begin
    FullExePath := TPath.Combine(LaunchBoxDir, AppPath);
    ExeDir      := ExtractFileDir(FullExePath);
  end
  else
  begin
    FullExePath := '';
    ExeDir      := '';
  end;

  // 1. RootFolder пусто → папка exe
  if RF = '' then
  begin
    Result := ExeDir;
    Exit;
  end;

  // 2. Абсолютный — как есть
  if TPath.IsPathRooted(RF) then
    Candidate := RF

  // 3. eXo\... → от LaunchBoxDir
  else if SGLMainForm.IsExoFirstFolder(RF) then
    Candidate := TPath.Combine(LaunchBoxDir, RF)

  // 4. ..\ или .\ → от ПОЛНОГО пути exe (один ..\ = папка файла)
  else if (RF = '..') or (RF = '.\') or
          RF.StartsWith('..\') or RF.StartsWith('../') then
  begin
    if FullExePath = '' then Exit;
    Candidate := TPath.Combine(FullExePath, RF);
  end

  // 5. Прочее относительное → от LaunchBoxDir
  else
    Candidate := TPath.Combine(LaunchBoxDir, RF);

  // Нормализация
  try
    Candidate := TPath.GetFullPath(Candidate);
  except
    Result := ExeDir;   // не смогли нормализовать — fallback
    Exit;
  end;

  // Не отрезаем "\" у корня диска: "C:\" → "C:\"
  if not ((Length(Candidate) = 3) and (Candidate[2] = ':') and
          (Candidate[3] = PathDelim)) then
    Candidate := ExcludeTrailingPathDelimiter(Candidate);

  // Существует — берём. Иначе — папка exe (безопасный дефолт).
  if TDirectory.Exists(Candidate) then
    Result := Candidate
  else
    Result := ExeDir;
end;

procedure TSGLMainFormHelper.LaunchGame(const RealIndex: Integer);
var
  Game: TGameData;
  EmuID, FullPath, EmuExe, EmuParams, ROMPath, CmdLine, WorkDir, EmuKey: string;
  UseEmulator: Boolean;
  EmuRequested: Boolean;
begin
  if (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;
  Game := FGameData[RealIndex];

  // === 1. Резолвим ID эмулятора ===
  EmuID := Trim(Game.Emulator);
  EmuRequested := EmuID <> '';

  if EmuID = '' then
    if Assigned(FEmuByPlatformDefaults) and
       FEmuByPlatformDefaults.TryGetValue(Game.Platforms, EmuID) then
      EmuRequested := True;

  // === 2. Ищем exe эмулятора ===
  UseEmulator := False;
  EmuExe      := '';
  EmuParams   := '';

  if EmuID <> '' then
    if Assigned(FEmuAppPaths) and
       FEmuAppPaths.TryGetValue(EmuID, EmuExe) and
       (Trim(EmuExe) <> '') then
    begin
      EmuExe := TPath.GetFullPath(TPath.Combine(LaunchBoxDir, EmuExe));
      UseEmulator := TFile.Exists(EmuExe);
    end;

  // === 3. Fallback (обычный запуск) ===
  if not UseEmulator then
  begin
    if EmuRequested and (Game.Emulator <> '') then
      OutputDebugString(PChar(Format(
        'Emulator not found for "%s": "%s"',
        [Game.GameName, Game.Emulator])));

    FullPath := TPath.Combine(LaunchBoxDir, Game.ApplicationPath);
    WorkDir  := ResolveGameWorkingDir(Game.ApplicationPath, Game.RootFolder);

    // ═════════ TEMP DEBUG ═════════
    {MessageBox(0,
      PChar(
        'Game: ' + Game.GameName + sLineBreak +
        'AppPath: ' + Game.ApplicationPath + sLineBreak +
        'RootFolder (raw): ' + Game.RootFolder + sLineBreak +
        sLineBreak +
        'Full path: ' + FullPath + sLineBreak +
        'Work dir:  ' + WorkDir + sLineBreak +
        sLineBreak +
        'Work dir exists: ' +
          BoolToStr(TDirectory.Exists(WorkDir), True)
      ),
      'DEBUG — LaunchGame (direct)',
      MB_OK or MB_ICONINFORMATION);}

    ShellOpen(FullPath, Game.CommandLine, WorkDir);
    Exit;
  end;

  // === 4. Запуск через эмулятор ===
  WorkDir := ExtractFileDir(EmuExe);
  ROMPath := TPath.GetFullPath(TPath.Combine(LaunchBoxDir, Game.ApplicationPath));

  CmdLine := Trim(Game.CommandLine);
  if CmdLine = '' then
  begin
    EmuKey := EmuID + '|' + Game.Platforms;
    if not (Assigned(FEmuCmdLines) and FEmuCmdLines.TryGetValue(EmuKey, EmuParams)) then
      EmuParams := '';
    CmdLine := Trim(EmuParams);
  end;

  if CmdLine <> '' then
    CmdLine := CmdLine + ' ';
  CmdLine := CmdLine + '"' + ROMPath + '"';

  // ═════════ TEMP DEBUG ═════════
  {MessageBox(0,
    PChar(
      'Game: ' + Game.GameName + sLineBreak +
      'Emulator ID: ' + EmuID + sLineBreak +
      'Emulator exe: ' + EmuExe + sLineBreak +
      sLineBreak +
      'ROM path: ' + ROMPath + sLineBreak +
      'Work dir: ' + WorkDir + sLineBreak +
      'CmdLine:  ' + CmdLine + sLineBreak +
      sLineBreak +
      'Work dir exists: ' +
        BoolToStr(TDirectory.Exists(WorkDir), True)
    ),
    'DEBUG — LaunchGame (emulator)',
    MB_OK or MB_ICONINFORMATION);}

  RunProcess(EmuExe, CmdLine, WorkDir, False);
end;

procedure TSGLMainFormHelper.StartTileLoadThread;
begin
  FTileThread := TThread.CreateAnonymousThread(TileLoadThreadProc);
  FTileThread.FreeOnTerminate := False;
  FTileThread.Start;
end;

// Миниатюры видимых элементов ListView
//------------------------------------------------------------------------------
function TSGLMainFormHelper.FindTileImage(const Platforms, GameName, ReleaseYear,
  ID, ForcedName: string): string;
const
  SUFFIXES: array[0..5] of string = ('', '-01', '-00', '-02', '-03', '-04');
var
  Idx: TDictionary<string, string>;
  FolderKey, FolderName: string;
  Bases: TArray<string>;
  Found: string;
  Lst: TStringList;
  FolderIdx: Integer;
  PriorityFolders: TArray<string>;

  function Norm(const S: string): string;
  const
    BadChars = ':"''/\<>|?*[]''';
  var
    i: Integer;
  begin
    Result := S;
    for i := 1 to Length(BadChars) do
      Result := StringReplace(Result, BadChars[i], '_', [rfReplaceAll]);
    Result := StringReplace(Result, Char($00B3), '#U00b3', [rfReplaceAll]);
    Result := StringReplace(Result, Char($00E9), 'e', [rfReplaceAll]);
    Result := StringReplace(Result, Char($00E0), 'a', [rfReplaceAll]);
    Result := StringReplace(Result, Char($00FF), 'y', [rfReplaceAll]);
    Result := LowerCase(Result);
  end;

    function LookupInDict(const Dict: TDictionary<string, string>): Boolean;
  var
    S, CurBase: string;
  begin
    Result := False;
    for CurBase in Bases do
      for S in SUFFIXES do
        if Dict.TryGetValue(CurBase + S, Found) then
        begin
          Result := True;
          Exit;
        end;
    if (ID <> '') and Dict.TryGetValue(Norm(ID), Found) then
      Result := True;
  end;

  procedure BuildIndex(const Platform, AFolderName: string;
    out Dict: TDictionary<string, string>);
  var
    RootDir, RootDirNorm, FilePath, FileDir, FileExt, BaseName: string;
    AllFiles: TStringDynArray;
  begin
    Dict := TDictionary<string, string>.Create;

    RootDir := IncludeTrailingPathDelimiter(LaunchBoxDir) + 'Images\' +
               Platform + '\' + AFolderName;
    if not TDirectory.Exists(RootDir) then Exit;

    RootDirNorm := ExcludeTrailingPathDelimiter(RootDir);
    AllFiles := TDirectory.GetFiles(RootDir, '*.*', TSearchOption.soAllDirectories);

    for FilePath in AllFiles do
    begin
      FileDir := ExcludeTrailingPathDelimiter(ExtractFileDir(FilePath));
      if not SameText(FileDir, RootDirNorm) then Continue;

      FileExt := LowerCase(ExtractFileExt(FilePath));
      if (FileExt <> '.jpg') and (FileExt <> '.jpeg') and (FileExt <> '.png') and
         (FileExt <> '.gif') and (FileExt <> '.bmp') then Continue;

      BaseName := Norm(TPath.GetFileNameWithoutExtension(FilePath));
      if not Dict.ContainsKey(BaseName) then
        Dict.Add(BaseName, FilePath);
    end;

    for FilePath in AllFiles do
    begin
      FileDir := ExcludeTrailingPathDelimiter(ExtractFileDir(FilePath));
      if SameText(FileDir, RootDirNorm) then Continue;

      FileExt := LowerCase(ExtractFileExt(FilePath));
      if (FileExt <> '.jpg') and (FileExt <> '.jpeg') and (FileExt <> '.png') and
         (FileExt <> '.gif') and (FileExt <> '.bmp') then Continue;

      BaseName := Norm(TPath.GetFileNameWithoutExtension(FilePath));
      if not Dict.ContainsKey(BaseName) then
        Dict.Add(BaseName, FilePath);
    end;
  end;

  function ImageModeToFolder(AMode: Integer): string;
  begin
    case AMode of
    1: Result := 'Screenshot - Gameplay';
    2: Result := 'Screenshot - Game Title';
    3: Result := 'Box - 3D';
    4: Result := 'Disc';
    5: Result := 'Cart - 3D';
    else
    Result := 'Box - Front';   // 0 — Boxes
   end;
  end;

begin
    Result := '';
  if Platforms = '' then Exit;

  // ── Набор папок: Primary, затем Secondary (если другая папка) ──
  SetLength(PriorityFolders, 1);
  PriorityFolders[0] := ImageModeToFolder(FImageSourceMode);
  if not SameText(ImageModeToFolder(FImageSourceMode2), PriorityFolders[0]) then
  begin
    SetLength(PriorityFolders, 2);
    PriorityFolders[1] := ImageModeToFolder(FImageSourceMode2);
  end;

  if ForcedName <> '' then
    Bases := [Norm(ForcedName)]
  else if ReleaseYear <> '' then
    Bases := [Norm(GameName),
              Norm(GameName + ' (' + ReleaseYear + ')'),
              Norm(GameName + '(' + ReleaseYear + ')')]
  else
    Bases := [Norm(GameName)];

  for FolderIdx := 0 to High(PriorityFolders) do
  begin
    FolderName := PriorityFolders[FolderIdx];
    FolderKey  := Platforms + '|' + FolderName;

    if not FTileFolderIndex.TryGetValue(FolderKey, Idx) then
    begin
      BuildIndex(Platforms, FolderName, Idx);
      FTileFolderIndex.Add(FolderKey, Idx);
    end;

    if (Idx.Count > 0) and LookupInDict(Idx) then
      Exit(Found);
  end;

  // Fallback — ТОЛЬКО в режиме «Boxes» (0).
  // В режимах «Screenshots» (1) и «Game title» (2) пользователь явно
  // выбрал категорию — fallback отключён.
  if FImageSourceMode = 0 then
  begin
    Lst := TStringList.Create;
    try
      Lst.Duplicates    := dupIgnore;
      Lst.CaseSensitive := False;
      try
        FindGameImages(Platforms, GameName, ReleaseYear, ID, ForcedName, Lst);
      except
      end;
      if Lst.Count > 0 then
        Result := Lst[0];
    finally
      Lst.Free;
    end;
  end;
end;

function TSGLMainFormHelper.GetTileBitmap(ItemIndex, RealIndex: Integer): TBitmap;
var
  Req: TTileRequest;
  E: TTileEntry;
  Queued: Boolean;
  MaxQueue: Integer;
begin
  Result := nil;
  if FClosing or (RealIndex < 0) or (RealIndex >= Length(FGameData)) then Exit;

  // 1. Ключ кэша
  Req.RawID := FGameData[RealIndex].ID;
  Req.ID    := Req.RawID;
  if Req.ID = '' then Req.ID := '#' + IntToStr(RealIndex);

  // 2. Уже загружено
  if FTileCache.TryGetValue(Req.ID, E) then
  begin
    E.LastUsed := GetTickCount;
    Exit(E.Bmp);
  end;

  // 3. Картинки нет — диск повторно не сканируем
  if FTileNoImage.ContainsKey(Req.ID) then Exit;

  // 4. Уже в очереди
  FTileLock.Enter;
  try
    Queued := FTileQueued.ContainsKey(Req.ID);
  finally
    FTileLock.Leave;
  end;
  if Queued then Exit;

  // 5. Собираем запрос в главном потоке (FGameData/NConfig из потока не трогаем)
  Req.Platform  := FGameData[RealIndex].Platforms;
  Req.RealIndex := RealIndex;
  Req.ItemIndex := ItemIndex;
  Req.GameName  := FGameData[RealIndex].GameName;
  Req.Year      := IntToStr(FGameData[RealIndex].ReleaseYear);
  Req.ForceName := '';
  if (Req.RawID <> '') and Assigned(NConfig) and
     NConfig.ValueExists(Req.Platform, Req.RawID) then
    Req.ForceName := Trim(NConfig.ReadString(Req.Platform, Req.RawID, ''));

  Req.Side := 0;
  if FViewAsList then
    Req.Side := Max(96, MulDiv(FListItemHeightImages.Height, 4, 3) + 16)
  else if FListItemHeightImages.Width > 512 then
    Req.Side := 512;

  // ── Размер очереди привязан к видимому — БЕЗ жёсткого 64 ──
  MaxQueue := GetVisibleTileCount * 2;
  if MaxQueue < 128 then MaxQueue := 128;

  // 6. Кладём в стек
  FTileLock.Enter;
  try
    FTileQueued.Add(Req.ID, True);
    FTileStack.Add(Req);
    while FTileStack.Count > MaxQueue do
    begin
      FTileQueued.Remove(FTileStack[0].ID);
      FTileStack.Delete(0);
    end;
    FTileEvent.SetEvent;
  finally
    FTileLock.Leave;
  end;
end;

procedure TSGLMainFormHelper.TileLoadThreadProc;
var
  Req: TTileRequest;
  Gen: Integer;
  HaveReq: Boolean;
begin
  CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    while not (TThread.CurrentThread.CheckTerminated or FClosing) do
    begin
      if FTileEvent.WaitFor(200) <> wrSignaled then Continue;

      repeat
        HaveReq := False;
        FTileLock.Enter;
        try
          if FTileStack.Count > 0 then
          begin
            // LIFO: самые свежие запросы (= то, что на экране сейчас) первыми
            Req := FTileStack[FTileStack.Count - 1];
            FTileStack.Delete(FTileStack.Count - 1);
            Gen := FTileGen;
            HaveReq := True;
          end
          else
            FTileEvent.ResetEvent;
        finally
          FTileLock.Leave;
        end;

        if HaveReq then
          try
            ProcessTileRequest(Req, Gen);
          except
            FTileLock.Enter;
            try
              FTileQueued.Remove(Req.ID);
            finally
              FTileLock.Leave;
            end;

            // Помечаем как "картинки нет" в главном потоке,
            // чтобы не пытаться снова и снова
            var FailedID := Req.ID;
            TThread.Queue(nil,
              procedure
              begin
                if FClosing or (csDestroying in ComponentState) then Exit;
                FTileNoImage.AddOrSetValue(FailedID, True);
              end);
          end;
      until (not HaveReq) or TThread.CurrentThread.CheckTerminated or FClosing;
    end;
  finally
    CoUninitialize;
  end;
end;

procedure TSGLMainFormHelper.ProcessTileRequest(const Req: TTileRequest; Gen: Integer);
var
  R: TTileRequest;
  Path: string;
  Lst: TStringList;
  Bmp: TBitmap;
  Attempt: Integer;
begin
  R := Req;
  Path := '';

  // 1. Путь: общий с hover кэш
  Path := FindTileImage(R.Platform, R.GameName, R.Year, R.RawID, R.ForceName);

  // 2. Декодирование сразу в нужный размер
  Bmp := nil;
  if Path <> '' then
    for Attempt := 1 to 2 do
    begin
      try
        Bmp := LoadScaledHoverBitmap(Path, R.Side);
      except
        Bmp := nil;
      end;
      if Assigned(Bmp) and (Bmp.Width > 0) then Break;
      FreeAndNil(Bmp);
    end;

  if TThread.CurrentThread.CheckTerminated or FClosing then
  begin
    Bmp.Free;
    Exit;
  end;

  // 3. Результат — в главный поток
  TThread.Queue(nil,
    procedure
    var
      E: TTileEntry;
    begin
      if FClosing or (csDestroying in ComponentState) or (Gen <> FTileGen) then
      begin
        FTileLock.Enter;
        try
          FTileQueued.Remove(R.ID);   // ← обязательно снять флаг
        finally
          FTileLock.Leave;
        end;
        Bmp.Free;
        Exit;
      end;

      FTileLock.Enter;
      try
        FTileQueued.Remove(R.ID);
      finally
        FTileLock.Leave;
      end;

      if Assigned(Bmp) and (Bmp.Width > 0) then
      begin
        // Защита от возможного перезаписывания (TObjectDictionary
        // не всегда вызывает освобождение старого значения)
        if FTileCache.ContainsKey(R.ID) then
          FTileCache.Remove(R.ID);

        E := TTileEntry.Create;
        E.Bmp := Bmp;
        E.LastUsed := GetTickCount;
        FTileCache.Add(R.ID, E);
        TrimTileCache;
      end
      else
      begin
        Bmp.Free;
        FTileNoImage.AddOrSetValue(R.ID, True);
      end;

      if not FTileRepaintPending then
      begin
        FTileRepaintPending := True;
        TThread.ForceQueue(nil,
          procedure
          begin
            FTileRepaintPending := False;
            if FClosing or (csDestroying in ComponentState) then Exit;
            ListView1.Invalidate;
          end, 40);
      end;
    end);
end;

procedure TSGLMainFormHelper.TrimTileCache;
const
  // Кэш = visible × 2 — запас на быструю прокрутку (пока грузится новая
  // страница, старая ещё в памяти → обратный скролл без перезагрузки).
  TILE_CACHE_MULT = 2;
  // Минимум — для свёрнутого / крошечного окна. НЕ верхний потолок.
  TILE_MIN_CACHE  = 128;
var
  Pair: TPair<string, TTileEntry>;
  OldestID: string;
  OldestAge, Age, NowTick: Cardinal;
  CacheMax: Integer;
begin
  CacheMax := GetVisibleTileCount * TILE_CACHE_MULT;
  if CacheMax < TILE_MIN_CACHE then CacheMax := TILE_MIN_CACHE;
  // ── Верхнего потолка НЕТ. Сколько видно × 2 — столько и держим. ──

  while FTileCache.Count > CacheMax do
  begin
    NowTick   := GetTickCount;
    OldestID  := '';
    OldestAge := 0;
    for Pair in FTileCache do
    begin
      Age := NowTick - Pair.Value.LastUsed;
      if (OldestID = '') or (Age > OldestAge) then
      begin
        OldestAge := Age;
        OldestID  := Pair.Key;
      end;
    end;
    if OldestID = '' then Break;
    FTileCache.Remove(OldestID);
  end;
end;

procedure TSGLMainFormHelper.ClearTileCache;
begin
  FTileLock.Enter;
  try
    Inc(FTileGen);
    FTileStack.Clear;
    FTileQueued.Clear;
    FTileCache.Clear;
    FTileNoImage.Clear;
  finally
    FTileLock.Leave;
  end;

  // Очищаем накопившиеся кэши превью при наведении
  FHoverLock.Enter;
  try
    FHoverPathCache.Clear;
    FHoverNotFoundCache.Clear;
    FHoverBitmapID := '';
    FHoverBitmap.SetSize(0, 0);
  finally
    FHoverLock.Leave;
  end;
end;

function TSGLMainFormHelper.GetVisibleTileCount: Integer;
var
  ListW, ListH, CellW, CellH, Cols, Rows, SbW, SbH: Integer;
begin
  Result := 0;
  if not ListView1.HandleAllocated then Exit;
  if not Assigned(FListItemHeightImages) then Exit;

  SbW := GetSystemMetrics(SM_CXVSCROLL);
  SbH := GetSystemMetrics(SM_CYHSCROLL);

  ListW := ListView1.ClientWidth  - SbW;
  ListH := ListView1.ClientHeight - SbH;
  if ListW < 50 then ListW := 50;
  if ListH < 50 then ListH := 50;

  CellW := FListItemHeightImages.Width  + 30;
  CellH := FListItemHeightImages.Height + 40;
  if CellW < 40 then CellW := 40;
  if CellH < 40 then CellH := 40;

  Cols := ListW div CellW;
  Rows := ListH div CellH;
  if Cols < 1 then Cols := 1;
  if Rows < 1 then Rows := 1;

  Result := Cols * Rows;
  // + запас на частично видимые по краям + префетч под прокрутку
  Inc(Result, Max(8, Result div 4));
end;

end.
