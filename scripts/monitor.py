"""Sends one command to a QEMU monitor: monitor.py SOCKET COMMAND"""
import socket, sys, time

with socket.socket(socket.AF_UNIX) as monitor:
    monitor.settimeout(3)
    monitor.connect(sys.argv[1])
    monitor.recv(4096)
    monitor.sendall((sys.argv[2] + "\n").encode())
    time.sleep(0.3)
