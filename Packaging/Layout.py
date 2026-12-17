import os, sys
from ds_store import DSStore
from mac_alias import Alias

root = sys.argv[1]
background = Alias.for_file(os.path.join(root, '.background', 'Winter.tiff'))
with DSStore.open(os.path.join(root, '.DS_Store'), 'w+') as store:
    store['.']['bwsp'] = dict(WindowBounds='{{140, 110}, {720, 480}}',
        ShowSidebar=False, ShowToolbar=False, ShowTabView=False,
        ShowStatusBar=False, ShowPathbar=False, ContainerShowSidebar=False)
    store['.']['icvp'] = dict(viewOptionsVersion=1, backgroundType=2,
        backgroundImageAlias=background.to_bytes(), gridOffsetX=0., gridOffsetY=0.,
        gridSpacing=100., arrangeBy='none', iconSize=116., textSize=13.,
        labelOnBottom=True, showIconPreview=True, showItemInfo=False)
    store['.']['vSrn'] = ('long', 1)
    store['.']['vstl'] = ('type', b'icnv')
    store['Total Jingle Bells.app']['Iloc'] = (190, 218)
    store['Applications']['Iloc'] = (530, 218)
