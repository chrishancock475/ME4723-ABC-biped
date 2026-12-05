"""Copy what the phone app needs from the repository into src/biped_app/resources (run before `briefcase build`):
the shipped walk sequences (pc_controller/sequences/*.txt, without last.txt) and the default gait plan
(analysis/results_bal_Bd48/viewer_data.json). tests/test_units.py fails while the copies differ from the originals."""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
RES = os.path.join(os.path.dirname(HERE), "src", "biped_app", "resources")


def pairs():
    sd = os.path.join(REPO, "pc_controller", "sequences")
    for f in sorted(os.listdir(sd)):
        if f.endswith(".txt") and f != "last.txt":
            yield os.path.join(sd, f), os.path.join(RES, "sequences", f)
    yield (os.path.join(REPO, "analysis", "results_bal_Bd48", "viewer_data.json"),
           os.path.join(RES, "results_bal_Bd48", "viewer_data.json"))


if __name__ == "__main__":
    for a, b in pairs():
        os.makedirs(os.path.dirname(b), exist_ok=True)
        shutil.copyfile(a, b)
        print("copied", os.path.relpath(a, REPO))
    keep = {os.path.basename(b) for a, b in pairs()}
    rd = os.path.join(RES, "sequences")
    for f in sorted(os.listdir(rd)):           # a sequence deleted from the repository goes from the phone app too
        if f not in keep:
            os.remove(os.path.join(rd, f))
            print("removed", os.path.join(rd, f))
