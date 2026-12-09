"""Upload assets/UI/*.png (or the files given) as Roblox images; prints name -> rbxassetid.

The key comes from ROBLOX_API_KEY (see tools/models/upload_model.py), never from arguments.
Usage: python -I tools/ui/upload_ui_images.py [file.png ...]
"""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "models"))
from upload_model import api_key, upload_image  # noqa: E402

USER_ID = "153530464"


def main():
	files = [Path(a) for a in sys.argv[1:]] or sorted((ROOT / "assets" / "UI").glob("*.png"))
	key = api_key()
	for path in files:
		image_id = upload_image(path, USER_ID, key)
		print(f'{path.stem} = "rbxassetid://{image_id}"', flush=True)


if __name__ == "__main__":
	main()
