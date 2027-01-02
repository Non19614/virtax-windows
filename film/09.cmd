for i in 1 2 3; do sashcord exec test-$i -- powershell -NoProfile "hostname; (Get-Process ping).Id"; done
