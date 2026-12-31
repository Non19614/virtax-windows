# Why Windows last started again from nothing: its own record. 41 is a start without a shutdown, 1001 a stop error.
Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001 } -MaxEvents 2 | ForEach-Object {
  $said = ([xml]$_.ToXml()).Event.EventData.Data | ForEach-Object { '{0}={1}' -f $_.Name, $_.'#text' }
  '{0} {1:s} {2}' -f $_.Id, $_.TimeCreated, ($said -join ' ')
}
Get-ChildItem C:\Windows\MEMORY.DMP, C:\Windows\Minidump\* -ErrorAction SilentlyContinue | ForEach-Object { '{0} {1}' -f $_.FullName, $_.Length }
