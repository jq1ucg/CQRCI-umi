unit uAcagDb;

{ ACAG master list (JCC / JCG / AJA ku) in the table cqrlog_common.jarl_mult_master:
  creation, one time import from the JARL web site, and loading into a TAcagModel.
  Works on its own database connection (main thread, short statements). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, uAcagMult;

const
  ACAG_URL_JCC = 'https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/jcc-list.txt';
  ACAG_URL_JCG = 'https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/jcg-list.txt';
  ACAG_URL_AJA = 'https://www.jarl.org/Japanese/A_Shiryo/A-2_jcc-jcg/ku-list.txt';

// Makes sure the master table exists and holds the lists (downloads them when
// it is empty), then loads the active entries into Items.
function AcagLoadMaster(out Items: TAcagItems; out Err: String): Boolean;
// Downloads one JARL list (Shift_JIS) and returns it as UTF-8 text.
function AcagDownload(const Url: String; out Text, Err: String): Boolean;

implementation

uses
  httpsend, blcksock, ssl_openssl, ssl_openssl_lib, LConvEncoding, sqldb,
  mysql80conn, dData, dUtils, uMyini;

function AcagDownload(const Url: String; out Text, Err: String): Boolean;
var
  http: THTTPSend;
  raw: RawByteString;
begin
  Result := False;
  Text := '';
  Err := '';
  http := THTTPSend.Create;
  try
    http.Timeout := 20000;
    http.UserAgent := 'CQRLOG_Improved';
    http.ProxyHost := cqrini.ReadString('Program', 'Proxy', '');
    http.ProxyPort := cqrini.ReadString('Program', 'Port', '');
    http.ProxyUser := cqrini.ReadString('Program', 'User', '');
    http.ProxyPass := cqrini.ReadString('Program', 'Passwd', '');
    if not http.HTTPMethod('GET', Url) then
    begin
      if http.Sock.LastError <> 0 then
        Err := http.Sock.LastErrorDesc + ' (' + IntToStr(http.Sock.LastError) + ')'
      else
        Err := 'HTTP ' + IntToStr(http.ResultCode) + ' ' + http.ResultString;
      exit;
    end;
    if (http.ResultCode < 200) or (http.ResultCode >= 300) then
    begin
      Err := 'HTTP ' + IntToStr(http.ResultCode) + ' ' + http.ResultString;
      exit;
    end;
    SetLength(raw, http.Document.Size);
    if http.Document.Size > 0 then
    begin
      http.Document.Position := 0;
      http.Document.ReadBuffer(raw[1], http.Document.Size);
    end;
    Text := ConvertEncoding(raw, 'cp932', EncodingUTF8);
    Result := Text <> '';
    if not Result then Err := 'empty answer';
  finally
    http.Free;
  end;
end;

procedure Exec(C: TMySQL80Connection; const Sql: String);
begin
  C.ExecuteDirect(Sql);
  C.Transaction.Commit;
end;

function ScalarInt(C: TMySQL80Connection; const Sql: String): Integer;
var
  Q: TSQLQuery;
begin
  Q := TSQLQuery.Create(nil);
  try
    Q.DataBase := C;
    Q.Transaction := C.Transaction;
    Q.ParseSQL := False;
    Q.SQL.Text := Sql;
    C.Transaction.StartTransaction;
    try
      Q.Open;
      Result := Q.Fields[0].AsInteger;
      Q.Close;
    finally
      C.Transaction.Rollback;
    end;
  finally
    Q.Free;
  end;
end;

procedure InsertItems(C: TMySQL80Connection; const A: TAcagItems);
const
  CHUNK = 200;
var
  i, n: Integer;
  S: String;
begin
  i := 0;
  while i < Length(A) do
  begin
    S := '';
    n := 0;
    while (i < Length(A)) and (n < CHUNK) do
    begin
      if S <> '' then S := S + ',';
      S := S + '(' + QuotedSqlStr(A[i].Code) + ',' + QuotedSqlStr(AcagKindName(A[i].Kind)) + ',' +
           QuotedSqlStr(A[i].Roma) + ',' + QuotedSqlStr(A[i].Name) + ',' +
           QuotedSqlStr(Copy(A[i].Code, 1, 2)) + ',' + IntToStr(A[i].Area) + ',0)';
      Inc(i);
      Inc(n);
    end;
    C.ExecuteDirect('INSERT INTO cqrlog_common.jarl_mult_master ' +
      '(code, kind, name_en, name_ja, pref_code, area, abolished) VALUES ' + S +
      ' ON DUPLICATE KEY UPDATE name_en=VALUES(name_en), name_ja=VALUES(name_ja), abolished=0');
  end;
  C.Transaction.Commit;
end;

function ImportAll(C: TMySQL80Connection; out Err: String): Boolean;
var
  txt, e: String;
  A: TAcagItems;
begin
  Result := False;
  SetLength(A, 0);
  if not AcagDownload(cqrini.ReadString('ACAG', 'UrlJcc', ACAG_URL_JCC), txt, e) then begin Err := 'JCC list: ' + e; exit end;
  AcagParseList(txt, akCity, 4, A);
  if not AcagDownload(cqrini.ReadString('ACAG', 'UrlJcg', ACAG_URL_JCG), txt, e) then begin Err := 'JCG list: ' + e; exit end;
  AcagParseList(txt, akGun, 5, A);
  if not AcagDownload(cqrini.ReadString('ACAG', 'UrlAja', ACAG_URL_AJA), txt, e) then begin Err := 'AJA list: ' + e; exit end;
  AcagParseList(txt, akAja, 6, A);
  if Length(A) < 500 then
  begin
    Err := 'The JARL lists could not be read (' + IntToStr(Length(A)) + ' entries).';
    exit;
  end;
  C.Transaction.StartTransaction;
  try
    C.ExecuteDirect('DELETE FROM cqrlog_common.jarl_mult_master');
    C.Transaction.Commit;
  except
    if C.Transaction.Active then C.Transaction.Rollback;
    raise;
  end;
  InsertItems(C, A);
  Result := True;
end;

function AcagLoadMaster(out Items: TAcagItems; out Err: String): Boolean;
var
  C: TMySQL80Connection;
  Q: TSQLQuery;
  n: Integer;
begin
  Result := False;
  Err := '';
  SetLength(Items, 0);
  C := nil;
  Q := nil;
  try
    try
      C := dmData.NewThreadConnection;
      // table (also created by an older build without name_ja)
      Exec(C, 'CREATE TABLE IF NOT EXISTS cqrlog_common.jarl_mult_master (' +
        ' code VARCHAR(10) NOT NULL PRIMARY KEY,' +
        ' kind ENUM(''JCC'',''JCG'',''AJA'') NOT NULL,' +
        ' name_en VARCHAR(80),' +
        ' pref_code VARCHAR(3) NOT NULL,' +
        ' area TINYINT NOT NULL,' +
        ' abolished TINYINT(1) NOT NULL DEFAULT 0,' +
        ' INDEX idx_pref (pref_code), INDEX idx_area (area)' +
        ') DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin');
      if ScalarInt(C, 'SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=''cqrlog_common'' ' +
         'AND table_name=''jarl_mult_master'' AND column_name=''name_ja''') = 0 then
        Exec(C, 'ALTER TABLE cqrlog_common.jarl_mult_master ADD COLUMN name_ja VARCHAR(80) NOT NULL DEFAULT ''''');
      n := ScalarInt(C, 'SELECT COUNT(*) FROM cqrlog_common.jarl_mult_master WHERE abolished = 0 AND name_ja <> ''''');
      if n = 0 then
        if not ImportAll(C, Err) then exit;
      Q := TSQLQuery.Create(nil);
      Q.DataBase := C;
      Q.Transaction := C.Transaction;
      Q.ParseSQL := False;
      Q.SQL.Text := 'SELECT code, kind, name_en, name_ja, pref_code, area FROM cqrlog_common.jarl_mult_master ' +
        'WHERE abolished = 0 ORDER BY kind, code';
      C.Transaction.StartTransaction;
      try
        Q.Open;
        n := 0;
        while not Q.Eof do
        begin
          if n >= Length(Items) then SetLength(Items, n + 512);
          Items[n].Code := Q.FieldByName('code').AsString;
          Items[n].Kind := AcagKindFromStr(Q.FieldByName('kind').AsString);
          Items[n].Roma := Q.FieldByName('name_en').AsString;
          Items[n].Name := Q.FieldByName('name_ja').AsString;
          Items[n].Pref := StrToIntDef(Q.FieldByName('pref_code').AsString, 0);
          Items[n].Area := Q.FieldByName('area').AsInteger;
          Inc(n);
          Q.Next;
        end;
        SetLength(Items, n);
        Q.Close;
      finally
        C.Transaction.Rollback;
      end;
      Result := n > 0;
      if not Result then Err := 'The ACAG master table is empty.';
    except
      on E: Exception do
      begin
        Err := E.Message;
        Result := False;
      end;
    end;
  finally
    Q.Free;
    C.Free;
  end;
end;

end.
