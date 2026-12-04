"""Start the app: python -m biped_app [sim]   (sim = a simulated robot, no hardware). Briefcase runs this too."""
import sys


def run():
    from .ui.app import main
    mode = "sim" if any(a.lower() in ("sim", "--sim") for a in sys.argv[1:]) else "ble"
    main(mode).main_loop()


if __name__ == "__main__":
    run()
