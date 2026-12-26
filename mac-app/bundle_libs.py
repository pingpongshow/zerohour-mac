"""Copies every non-system library a program needs into one folder and points all of them at it.
usage: bundle_libs.py <program> <library folder> [folders to search for @rpath libraries...]"""
import os, shutil, subprocess, sys

program, out, search = sys.argv[1], sys.argv[2], sys.argv[3:] + ['/opt/homebrew/lib']

def run(*a):
    return subprocess.run(a, check=True, capture_output=True, text=True).stdout

def deps(path):
    own = run('otool', '-D', path).splitlines()[1:]
    names = [l.split(' (')[0].strip() for l in run('otool', '-L', path).splitlines()[1:]]
    return [n for n in names if n not in own and not n.startswith(('/usr/lib/', '/System/'))]

def rpaths(path):
    r, take = [], False
    for l in run('otool', '-l', path).splitlines():
        l = l.strip()
        if l == 'cmd LC_RPATH': take = True
        elif take and l.startswith('path '): r.append(l[5:].rsplit(' (', 1)[0]); take = False
    return r

def find(name, user):
    base = os.path.basename(name)
    if name.startswith('/'): places = [name]
    else: places = [os.path.join(os.path.dirname(user), base)] + [os.path.join(d, base) for d in search]
    for p in places:
        if os.path.exists(p): return os.path.realpath(p)
    sys.exit(f'missing library {name}, needed by {user}')

copied, todo = {}, [(program, program)]      # library name -> original file
while todo:
    dest, original = todo.pop()
    changes = []
    for name in deps(dest):
        source, base = find(name, original), os.path.basename(name)
        if copied.setdefault(base, source) != source: sys.exit(f'two different libraries are called {base}')
        target = os.path.join(out, base)
        if not os.path.exists(target):
            shutil.copy(source, target); os.chmod(target, 0o755); todo.append((target, source))
        if name != '@rpath/' + base: changes += ['-change', name, '@rpath/' + base]
    for r in dict.fromkeys(rpaths(dest)): changes += ['-delete_rpath', r]
    if dest == program: changes += ['-add_rpath', '@executable_path/../Frameworks']
    else: changes += ['-id', '@rpath/' + os.path.basename(dest)]
    r = subprocess.run(['install_name_tool', *changes, dest], capture_output=True, text=True)
    if r.returncode: sys.exit(r.stderr)
print(f'{len(copied)} libraries bundled')
