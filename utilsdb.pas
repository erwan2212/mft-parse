unit utilsdb;

{$mode delphi}{$H+}

interface

uses
    sqlite3conn, // Pour la connexion SQLite
    sqldb,       // Pour les composants SQL
    db,          // Pour les opérations de base de données
    SysUtils,windows;

type
  TSQLite3ConnectionX = class(TSQLite3Connection)
  public
    // Run raw SQL straight through sqlite3_exec, bypassing the FCL transaction
    // layer. Required for PRAGMAs (journal_mode, synchronous, locking_mode)
    // that SQLite refuses to change while a transaction is active.
    procedure RunRaw(const sql: string);
  end;

var
    //
  Conn: TSQLite3ConnectionX;
  Trans: TSQLTransaction;
  Query: TSQLQuery=nil;
  InsertPrepared: Boolean = false;

  function insert_db_wide(MFT_Record_No:dword;ParentReferenceNo:int64;filename,filepath:widestring;filesize:int64;FileCreationTime,FileChangeTime,LastWriteTime,LastAccessTime:string;FileAttributes:dword;flags:word):boolean;
  function insert_db(MFT_Record_No:dword;ParentReferenceNo:int64;filename,filepath:string;filesize:int64;FileCreationTime,FileChangeTime,LastWriteTime,LastAccessTime:string;FileAttributes:dword;flags:word):boolean;
  function delete_db_files(const dbname:string):boolean;
  function create_db(encoding:string='';dbname:string='mft.db3'):boolean;
  function close_db:boolean;
  procedure sqlite_version();

  var
    sqlite3_threadsafe:function():integer;stdcall;

implementation

procedure TSQLite3ConnectionX.RunRaw(const sql: string);
begin
  execsql(sql);  // inherited protected helper: sqlite3_exec on the raw handle
end;

function insert_db_wide(MFT_Record_No:dword;ParentReferenceNo:int64;filename,filepath:widestring;filesize:int64;FileCreationTime,FileChangeTime,LastWriteTime,LastAccessTime:string;FileAttributes:dword;flags:word):boolean;
var
  //Query: TSQLQuery;
  dummy:dword;
begin
  result:=false;
   //Trans.StartTransaction;
   // Prepare the INSERT statement ONCE; re-assigning SQL.Text per row would
   // trigger OnChangeSQL -> UnPrepare + SQL re-parse + sqlite3_prepare_v2 on
   // every record (millions of recompiles). Set it once, reuse the statement.
   if not InsertPrepared then
      begin
        if query=nil then
          begin
            Query := TSQLQuery.Create(nil);
            Query.Database := Conn;
          end;
        Query.SQL.Text := 'INSERT INTO files (MFT_Record_No, ParentReferenceNo, FileName, FilePath, FileSize, FileCreationTime, FileChangeTime, LastWriteTime, LastAccessTime, FileAttributes, Flags) ' +
                          'VALUES (:MFT_Record_No, :ParentReferenceNo, :FileName, :FilePath, :FileSize, :FileCreationTime, :FileChangeTime, :LastWriteTime, :LastAccessTime, :FileAttributes, :Flags)';
        InsertPrepared := true;
      end;

   // Insertion d'un enregistrement
         Query.Params.ParamByName('MFT_Record_No').AsInteger := MFT_Record_No;
         Query.Params.ParamByName('ParentReferenceNo').AsLargeInt := ParentReferenceNo;
         Query.Params.ParamByName('FileName').AswideString := FileName;
         Query.Params.ParamByName('FilePath').AswideString := FilePath;
         Query.Params.ParamByName('FileSize').AsLargeInt  := FileSize;
         Query.Params.ParamByName('FileCreationTime').AsString := FileCreationTime;
         Query.Params.ParamByName('FileChangeTime').AsString := FileChangeTime;
         Query.Params.ParamByName('LastWriteTime').AsString := LastWriteTime;
         Query.Params.ParamByName('LastAccessTime').AsString := LastAccessTime;
         Query.Params.ParamByName('FileAttributes').AsInteger := FileAttributes;
         Query.Params.ParamByName('Flags').AsInteger := Flags;
         try
         Query.ExecSQL;
         except
         on e:exception do writeln(inttostr(MFT_Record_No)+' - '+e.message);
         end;

         // Validation de la transaction
         //Trans.Commit;

    //Query.Free;
   result:=true;
end;

function insert_db(MFT_Record_No:dword;ParentReferenceNo:int64;filename,filepath:string;filesize:int64;FileCreationTime,FileChangeTime,LastWriteTime,LastAccessTime:string;FileAttributes:dword;flags:word):boolean;
var
  //Query: TSQLQuery;
  dummy:dword;
begin
  result:=false;
   //Trans.StartTransaction;
   // Prepare the INSERT statement ONCE; re-assigning SQL.Text per row would
   // trigger OnChangeSQL -> UnPrepare + SQL re-parse + sqlite3_prepare_v2 on
   // every record (millions of recompiles). Set it once, reuse the statement.
   if not InsertPrepared then
      begin
        if query=nil then
          begin
            Query := TSQLQuery.Create(nil);
            Query.Database := Conn;
          end;
        Query.SQL.Text := 'INSERT INTO files (MFT_Record_No, ParentReferenceNo, FileName, FilePath, FileSize, FileCreationTime, FileChangeTime, LastWriteTime, LastAccessTime, FileAttributes, Flags) ' +
                          'VALUES (:MFT_Record_No, :ParentReferenceNo, :FileName, :FilePath, :FileSize, :FileCreationTime, :FileChangeTime, :LastWriteTime, :LastAccessTime, :FileAttributes, :Flags)';
        InsertPrepared := true;
      end;

   // Insertion d'un enregistrement
         Query.Params.ParamByName('MFT_Record_No').AsInteger := MFT_Record_No;
         Query.Params.ParamByName('ParentReferenceNo').AsLargeInt := ParentReferenceNo;
         Query.Params.ParamByName('FileName').AsString := FileName;
         Query.Params.ParamByName('FilePath').AsString := FilePath;
         Query.Params.ParamByName('FileSize').AsLargeInt  := FileSize;
         Query.Params.ParamByName('FileCreationTime').AsString := FileCreationTime;
         Query.Params.ParamByName('FileChangeTime').AsString := FileChangeTime;
         Query.Params.ParamByName('LastWriteTime').AsString := LastWriteTime;
         Query.Params.ParamByName('LastAccessTime').AsString := LastAccessTime;
         Query.Params.ParamByName('FileAttributes').AsInteger := FileAttributes;
         Query.Params.ParamByName('Flags').AsInteger := Flags;
         try
         Query.ExecSQL;
         except
         on e:exception do writeln(inttostr(MFT_Record_No)+' - '+e.message);
         end;

         // Validation de la transaction
         //Trans.Commit;

    //Query.Free;
   result:=true;
end;

{
SQLite does not have a storage class set aside for storing dates and/or times.
Instead, the built-in Date And Time Functions of SQLite are capable of storing dates and times as TEXT, REAL, or INTEGER values:
TEXT as ISO8601 strings ("YYYY-MM-DD HH:MM:SS.SSS").
REAL as Julian day numbers, the number of days since noon in Greenwich on November 24, 4714 B.C. according to the proleptic Gregorian calendar.
INTEGER as Unix Time, the number of seconds since 1970-01-01 00:00:00 UTC.

If you use TEXT storage class to store date and time value, you need to use the ISO8601 string format as follows:
YYYY-MM-DD HH:MM:SS.SSS
... or else dont use date and time functions against the stored data
}

// Delete the previous database (and any leftover WAL/journal files) so that
// every new scan starts from a clean slate instead of appending to the old one.
// Returns false if any file could not be removed, or if the main database file
// still exists afterwards (e.g. locked by another process, read-only, no rights).
function delete_db_files(const dbname:string):boolean;
var
  names: array of string;
  i: integer;
begin
  result:=true;
  SetLength(names,4);
  names[0]:=dbname;
  names[1]:=dbname+'-journal';
  names[2]:=dbname+'-wal';
  names[3]:=dbname+'-shm';
  for i:=0 to High(names) do
    if FileExists(names[i]) then
      begin
      try
        if not SysUtils.DeleteFile(names[i]) then
          begin
          writeln('ERROR : could not delete previous file '+names[i]);
          result:=false;
          end;
      except
        on e:exception do
          begin
          writeln('ERROR : could not delete previous file '+names[i]+' : '+e.message);
          result:=false;
          end;
      end;
      end;
  // Belt and braces : verify the main database file is really gone.
  if FileExists(dbname) then
    begin
    writeln('ERROR : previous database '+dbname+' still exists after deletion attempt.');
    writeln('        Close any program holding it open (PowerShell, sqlite browser, ...) and retry.');
    result:=false;
    end;
end;

function create_db(encoding:string='';dbname:string='mft.db3'):boolean;
var
//Query: TSQLQuery;
  lib:thandle;
begin
  result:=false;
  // Every new scan must flush the previous DB. If the old file cannot be
  // deleted, abort instead of silently appending to a stale database.
  if not delete_db_files(dbname) then
    begin
    writeln('ERROR : previous database could not be flushed - aborting to avoid mixing scans.');
    exit;
    end;
  try
  //init
  Conn := TSQLite3ConnectionX.Create(nil);
  Trans := TSQLTransaction.Create(nil);
  Query := TSQLQuery.Create(nil);
  //config
  Conn.DatabaseName := dbname;
  Conn.Transaction := Trans;
  //Trans.Database := Conn;  //needed?
  Query.Database := Conn;
  //Query.Transaction := Trans; //needed?
  //
  Conn.Open;
  // Speed pragmas. journal_mode=OFF + synchronous=OFF trade crash-recovery for
  // speed; acceptable here because the DB is regenerated from the MFT on demand.
  // These must run BEFORE a transaction is open (SQLite rejects them inside one),
  // so they go through sqlite3_exec directly via RunRaw rather than ExecuteDirect
  // (which would auto-start the transaction). cache_size is in KiB.
  Conn.RunRaw('PRAGMA journal_mode = OFF;');
  Conn.RunRaw('PRAGMA synchronous = OFF;');
  Conn.RunRaw('PRAGMA temp_store = MEMORY;');
  Conn.RunRaw('PRAGMA cache_size = -65536;');
  Trans.StartTransaction;
  InsertPrepared := false;
  //writeln('query.Transaction.Active='+BoolToStr (query.Transaction.Active)) ;

  //sqlite_version;

  //chcp 65001 ?
  if encoding<>'' then
     begin
       writeln('setting ENCODING to '+encoding);
       Conn.ExecuteDirect('pragma ENCODING="'+encoding+'";');
     end;

  {
  Conn.ExecuteDirect('PRAGMA journal_mode= off;'); //memory or off
  Conn.ExecuteDirect('PRAGMA locking_mode = EXCLUSIVE;');
  Conn.ExecuteDirect('PRAGMA temp_store = MEMORY;');
  Conn.ExecuteDirect('PRAGMA cache_size = 4000000;');
  }
  //Conn.ExecuteDirect('PRAGMA synchronous = OFF;'); //or normal --> Safety level may not be changed inside a transaction



  {
  lib:=loadlibrary('sqlite3.dll');
  sqlite3_threadsafe:=getProcAddress(lib,'sqlite3_threadsafe');
  writeln('sqlite3_threadsafe='+inttostr(sqlite3_threadsafe));
  }

  //Query.SQL.Text := 'DROP TABLE IF EXISTS files;';
  //Query.ExecSQL;
  Conn.ExecuteDirect('DROP TABLE IF EXISTS files;');

  Conn.ExecuteDirect('CREATE TABLE IF NOT EXISTS files (' +
                    'ID INTEGER PRIMARY KEY, ' +
                    'MFT_Record_No INTEGER, ' +
                    'ParentReferenceNo INTEGER, ' +
                    'FileName TEXT, ' +
                    'FilePath TEXT, ' +
                    'FileSize INTEGER, ' +
                    'FileCreationTime TEXT, ' +
                    'FileChangeTime TEXT, ' +
                    'LastWriteTime TEXT, ' +
                    'LastAccessTime TEXT, '+
                    'FileAttributes INTEGER, '+
                    'Flags INTEGER);');

   Trans.Commit;
   //Query.Free;
   writeln('***************************************');
   writeln('database '+dbname+' created');
   result:=true;
    except
    on e:exception do writeln(e.message);
    end;

end;

function close_db:boolean;
begin
  result:=false;
  InsertPrepared := false;
  try
  Query.Free;
  trans.Commit ;;
  Conn.Close;
  trans.free;
  Conn.Free;
  writeln('***************************************');
  writeln('database closed');
  result:=true;
  except
    on e:exception do writeln(e.message);
  end;

end;

procedure sqlite_version();
var
  version:string;
begin
  if query=nil then Query := TSQLQuery.Create(nil);
  Query.Database := Conn;


  try
  Query.SQL.Text := 'select sqlite_version();';
  Query.open;

      //
      Version := Query.Fields[0].AsString;
      WriteLn('sqlite_version: ', Version);

      Query.Close;

   writeln('***************************************');
   writeln('database mft.db3 created');

    except
    on e:exception do writeln(e.message);
    end;

end;



end.

