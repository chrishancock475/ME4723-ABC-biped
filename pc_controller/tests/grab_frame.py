"""grab_frame.py <out.jpg> [camera]  - save one settled frame from the camera (default 1, the C270)."""
import sys
import cv2

out = sys.argv[1]
cam = int(sys.argv[2]) if len(sys.argv) > 2 else 1
cap = cv2.VideoCapture(cam, cv2.CAP_DSHOW)
if not cap.isOpened():
    sys.exit(f"camera {cam} did not open")
for _ in range(15):          # let exposure settle
    ok, f = cap.read()
cap.release()
if not ok:
    sys.exit("no frame")
cv2.imwrite(out, f)
print(out)
