from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
import os
root = Path('distribution/toy/project')
font = TTFont(Path(os.environ['WINDIR'])/'Fonts/NotoSansSC-VF.ttf')
chars = ''.join(p.read_text(encoding='utf8') for p in root.rglob('*.gd'))
chars += ''.join(bytes([x,y]).decode('gb2312',errors='ignore') for x in range(161,248) for y in range(161,255))
sub = subset.Subsetter()
sub.populate(unicodes=set(range(32,256)) | set(map(ord,chars)) | set(range(0x2000,0x2070)))
sub.subset(font)
instantiateVariableFont(font,{'wght':500},inplace=True)
font.save(root/'art'/'toy-ui.ttf')
print(len(font.getBestCmap()), (root/'art'/'toy-ui.ttf').stat().st_size)