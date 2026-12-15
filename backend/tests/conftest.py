import os
import tempfile

_test_data = None
_old_data = None

def pytest_configure(config):
    global _test_data, _old_data
    _old_data = os.environ.get("PINN_LAB_DATA")
    _test_data = tempfile.TemporaryDirectory(prefix="pinn-tests-")
    os.environ["PINN_LAB_DATA"] = _test_data.name

def pytest_unconfigure(config):
    if _old_data is None:
        os.environ.pop("PINN_LAB_DATA", None)
    else:
        os.environ["PINN_LAB_DATA"] = _old_data
    if _test_data is not None:
        _test_data.cleanup()
