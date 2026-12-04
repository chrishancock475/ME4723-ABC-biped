"""Run the ported checks without pytest: python tests/run_tests.py [module ...]. Runs every test_* function of each
module in file order (as pytest does) and prints a summary. Exit code 0 = everything passed."""
from __future__ import annotations

import importlib
import inspect
import os
import sys
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
MODULES = ["test_units", "test_controller", "test_teaching", "test_walkseq", "test_imucal", "test_ui"]


def main(names):
    passed = failed = 0
    for name in names or MODULES:
        mod = importlib.import_module(name)
        fns = [(n, f) for n, f in vars(mod).items() if n.startswith("test_") and inspect.isfunction(f)]
        fns.sort(key=lambda nf: nf[1].__code__.co_firstlineno)
        for n, f in fns:
            print("==== %s::%s" % (name, n), flush=True)
            try:
                f()
                passed += 1
                print("ok   %s::%s" % (name, n), flush=True)
            except Exception:
                failed += 1
                print("FAILED %s::%s\n%s" % (name, n, traceback.format_exc()), flush=True)
    print("\n%d test functions passed, %d failed" % (passed, failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
