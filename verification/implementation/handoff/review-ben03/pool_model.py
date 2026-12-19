import os, signal, threading, time, sys
from concurrent.futures import ThreadPoolExecutor
def job(n):
    print("start", n, flush=True); time.sleep(0.7); print("end", n, flush=True)
threading.Timer(0.3, lambda: os.kill(os.getpid(), signal.SIGINT)).start()
try:
    with ThreadPoolExecutor(2) as pool:
        for f in [pool.submit(job, n) for n in range(6)]:
            f.result()
except KeyboardInterrupt:
    print("KeyboardInterrupt reached main")
