(sashcord tunnel build-1 18080:8080 & sleep 6; curl -s http://127.0.0.1:18080/; echo; kill %1)
