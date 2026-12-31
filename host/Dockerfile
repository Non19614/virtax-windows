# Sashcord's host service. virtax's worker runs the program itself, as a process, from this image's files.
FROM scratch
COPY out/sashcord-host /sashcord-host
ENTRYPOINT ["/sashcord-host"]
