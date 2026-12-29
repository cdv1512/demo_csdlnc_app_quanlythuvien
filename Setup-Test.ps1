param(
    [string]$Server = 'lpc:.',
    [string]$Database = 'LibraryPractice_Stage2_Test_20261208_A'
)
$ErrorActionPreference = 'Stop'
if ($Database -cnotmatch '^LibraryPractice_Stage2_Test_[A-Za-z0-9_]{1,45}$') {
    throw 'Choose a new database named LibraryPractice_Stage2_Test_<suffix>.'
}

function Invoke-SetupSql {
    param([string]$Target, [string[]]$Arguments)
    & sqlcmd -S $Server -E -C -I -b -V 11 -l 8 -t 240 -f 65001 -d $Target @Arguments
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd returned $LASTEXITCODE for $Target." }
}

Invoke-SetupSql master @('-Q', @"
IF DB_ID(N'$Database') IS NOT NULL THROW 53000, 'The target database already exists. Choose a new name.', 1;
CREATE DATABASE [$Database];
"@)
Invoke-SetupSql $Database @('-Q', @"
EXEC sys.sp_addextendedproperty @name=N'Stage2Benchmark', @value=N'isolated-v1';
"@)
foreach ($file in '00_Schema.sql', '00_Procedures.sql', '00_Seed.sql', '01_Baseline.sql') {
    Invoke-SetupSql $Database @('-i', (Join-Path $PSScriptRoot $file))
}
