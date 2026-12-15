"""Serialize CPU training and benchmarking to avoid shared RNG and timing interference."""
from threading import RLock
from functools import wraps
compute_lock=RLock()
def serialized(fn):
    @wraps(fn)
    def wrapped(*a,**kw):
        with compute_lock:return fn(*a,**kw)
    return wrapped
