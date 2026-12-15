param([Parameter(ValueFromRemainingArguments = $true)][string[]]$FlutterArguments)
$ErrorActionPreference = 'Stop'
$taskTools = Join-Path $env:USERPROFILE '.local\share\easylanguages-tools'
$taskFlutter = Join-Path $taskTools 'flutter\bin\flutter.bat'
if (Test-Path -LiteralPath $taskFlutter) {
    $env:PATH = "$(Join-Path $taskTools 'git\cmd');$(Join-Path $taskTools 'flutter\bin');$env:PATH"
} else {
    $taskFlutter = (Get-Command flutter -ErrorAction Stop).Source
}
& $taskFlutter --no-version-check --suppress-analytics @FlutterArguments
exit $LASTEXITCODE
