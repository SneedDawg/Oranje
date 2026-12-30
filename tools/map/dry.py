"""python3 dry.py GAME : makes GAME/map/dry.png, white where neither sea, lake nor stream runs. Run again when ground.jpg or raised.png changes."""
import sys
import numpy as np
from PIL import Image, ImageFilter
Image.MAX_IMAGE_PIXELS = None
G = sys.argv[1] + '/map/'
a = np.array(Image.open(G + 'ground.jpg').resize((6000, 4300), Image.BOX)).astype(int)
w = np.array(Image.open(G + 'raised.png').split()[1].resize((6000, 4300), Image.BOX))
wet = (a[..., 2] - a[..., 0] > 8) & (a[..., 2] > a[..., 1] - 12) | (w < 240)
Image.fromarray((wet * 255).astype('uint8')).filter(ImageFilter.MaxFilter(3)).resize((3000, 2150), Image.BOX).point(lambda v: 0 if v > 90 else 255).convert('L').save(G + 'dry.png', optimize=True)
