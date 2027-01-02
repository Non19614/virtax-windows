sashcord exec build-1 -- powershell -NoProfile "(Get-CimInstance Win32_OperatingSystem).Caption; hostname; whoami"
