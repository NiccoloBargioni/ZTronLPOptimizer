import os, shutil, subprocess, sys, tempfile
SRC="/private/tmp/claude-501/s/736123844598/scratchpad/ben03/review/reviewer"
files=["watchdog.py","sweep.py","run-panel.py","compare.py","test_watchdog.py","panel-quick.txt"]
M={
"M01 >= limit":("watchdog.py","rss > limit_bytes","rss >= limit_bytes"),
"M02 INTERVAL 8":("watchdog.py","INTERVAL = 2.0","INTERVAL = 8.0"),
"M03 no stopped-check before kill":("watchdog.py"," and not stopped.is_set():\n                proc.kill()",":\n                proc.kill()"),
"M04 ps no timeout":("watchdog.py","timeout=PS_TIMEOUT).stdout\n    except","timeout=None).stdout\n    except"),
"M05 multi-field ps":("watchdog.py","len(fields) != 1","len(fields) < 1"),
"M06 no return after kill":("watchdog.py","on_kill(rss)\n                return","on_kill(rss)"),
"M07 non-daemon":("watchdog.py","daemon=True","daemon=False"),
"M08 pool ignores cap":("sweep.py","ThreadPoolExecutor(opts.parallel)","ThreadPoolExecutor(asked)"),
"M09 resume ignored":("sweep.py","todo = [n for n in names if n not in done]","todo = list(names)"),
"M10 process timer never":("sweep.py","threading.Timer(timeout, proc.kill)","threading.Timer(timeout * 1000, proc.kill)"),
"M11 sweep no stop_watch":("sweep.py","        stop_watch()  # after this, `kills` is final\n","        pass\n"),
"M12 unknown --only continues":("sweep.py","            sys.exit(2)\n    names","            pass\n    names"),
"M13 panel drop or-memory":("run-panel.py","or timed_out or code != 0 or memory else","or timed_out or code != 0 else"),
"M14 panel no stop_watch":("run-panel.py","        stop_watch()  # after this, `kills` is final\n","        pass\n"),
"M15 sweep no kill on exception":("sweep.py","if proc.poll() is None:  # only","if False:  # only"),
"M16 read only after 2s":("watchdog.py","    def loop():\n        while not stopped.is_set():\n","    def loop():\n        stopped.wait(INTERVAL)\n        while not stopped.is_set():\n"),
"M17 stop no join":("watchdog.py","            thread.join()","            pass"),
"M18 no on_kill rss None guard (rss None kills)":("watchdog.py","if rss is not None and rss > limit_bytes","if rss is None or rss > limit_bytes"),
}
names=sys.argv[1:] or list(M)
for k in names:
    f,a,b=M[k]
    d=tempfile.mkdtemp(prefix="mut-",dir=SRC)
    for x in files: shutil.copy(os.path.join(SRC,x),d)
    p=os.path.join(d,f); s=open(p).read()
    assert s.count(a)==1,(k,s.count(a))
    open(p,"w").write(s.replace(a,b))
    try:
        r=subprocess.run([sys.executable,"-I",os.path.join(d,"test_watchdog.py")],capture_output=True,text=True,timeout=200)
        tail=r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "?"
        fails=[l for l in r.stderr.splitlines() if l.startswith(("FAIL:","ERROR:"))]
        print(k,"=>","exit",r.returncode,tail,fails,flush=True)
    except subprocess.TimeoutExpired:
        print(k,"=> TIMEOUT",flush=True)
    shutil.rmtree(d,ignore_errors=True)
