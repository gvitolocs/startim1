# Ghidra script: name functions from kernel/kallsyms.txt (address symbol-type name, type T/t = text).
# Usage: import Image.raw as Raw Binary, language ARM:LE:32:v7, base 0xc0008000, run this script,
# then pick kallsyms.txt in the file chooser.
from ghidra.program.model.symbol import SourceType
from java.io import File

f = askFile("kallsyms.txt", "Import")
currentProgram  # noqa
fm = currentProgram.getFunctionManager()
st = currentProgram.getSymbolTable()
listing = currentProgram.getListing()
n = 0
for line in open(f.getAbsolutePath()):
    parts = line.split()
    if len(parts) < 3:
        continue
    addr_s, typ, name = parts[0], parts[1], parts[2]
    if typ not in ("T", "t", "W", "w"):
        continue
    try:
        addr = toAddr(addr_s)
    except Exception:
        continue
    if not currentProgram.getMemory().contains(addr):
        continue
    if fm.getFunctionAt(addr) is None:
        createFunction(addr, name)
    else:
        st.createLabel(addr, name, SourceType.IMPORTED)
    n += 1
print("kallsyms: %d symbols applied" % n)
