# 启动器：运行 power-check.ps1，出任何错误都弹窗显示，并记到 error.txt
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
try {
  & (Join-Path $here 'power-check.ps1')
} catch {
  $msg = $_.Exception.Message + "`r`n" + $_.InvocationInfo.PositionMessage
  Set-Content -Path (Join-Path $here 'error.txt') -Value $msg -Encoding UTF8
  Add-Type -AssemblyName PresentationFramework
  [void][System.Windows.MessageBox]::Show("Script error (please screenshot for Claude):`r`n`r`n" + $msg, 'Power Check')
}
