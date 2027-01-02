#!/usr/bin/env python3
"""Has EDK II's Mbed TLS for runtime drivers take all its memory from the pool it sets aside for that: runtime-memory.py EDK2

A runtime driver goes on working after the system has started, when the firmware's own AllocatePool and FreePool are gone. The library
has a pool for that time, behind malloc and free, which moves with the driver when the system gives it new addresses. But Mbed TLS itself,
and five of the library's own files, ask AllocateZeroPool. Windows fell over there as it renewed a Secure Boot key.
"""
import pathlib, re, sys

crypto = pathlib.Path(sys.argv[1]) / "CryptoPkg/Library"
ours = crypto / "BaseCryptLibMbedTls"
files = [crypto / "MbedTlsLib/CrtWrapper.c", *(ours / name for name in ("Pk/CryptPkcs7VerifyCommon.c", "Pk/CryptX509.c", "Pk/CryptRsaBasic.c", "Hmac/CryptHmac.c", "SysCall/TimerWrapper.c"))]
says = "VOID *EFIAPI RuntimeZeroPool (UINTN Size);\r\nVOID EFIAPI RuntimeFreePool (VOID *Buffer);\r\n"

for file in files:
    text = file.read_bytes().decode()
    text, asked = re.subn(r"\bAllocateZeroPool \(", "RuntimeZeroPool (", text)
    text, freed = re.subn(r"(?<![\w.])FreePool \((?!\))", "RuntimeFreePool (", text)
    last = [m.end() for m in re.finditer(r"^#include .*\n", text, re.M)][-1]
    assert asked, file
    file.write_bytes((text[:last] + "\r\n" + says + text[last:]).encode())
    print(f"{file.name}: {asked} asked, {freed} freed")

pool = ours / "SysCall/RuntimeMemAllocation.c"
pool.write_bytes(pool.read_bytes() + b"""\r
VOID *\r
EFIAPI\r
RuntimeZeroPool (\r
  UINTN  Size\r
  )\r
{\r
  VOID  *Buffer;\r
\r
  Buffer = malloc (Size);\r
  if (Buffer != NULL) {\r
    ZeroMem (Buffer, Size);\r
  }\r
\r
  return Buffer;\r
}\r
\r
VOID\r
EFIAPI\r
RuntimeFreePool (\r
  VOID  *Buffer\r
  )\r
{\r
  free (Buffer);\r
}\r
""")
