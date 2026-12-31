pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "wallpaper"

// Extracts restrained matugen dark accent/tint and samples the top 32px wallpaper
// strip (left / center / right) à la Quickintosh so bar text stays legible with no scrim.
QtObject {
    id: root

    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME")
        || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/matugen.json"

    property string cachedImage: ""
    property bool topLeftIsLight: false
    property bool topCenterIsLight: false
    property bool topRightIsLight: false

    property color darkAccent: "#0A84FF"
    property color darkOnAccent: "#FFFFFF"
    property color darkTint: "#16181E"

    property bool hydrated: false
    property string pendingImage: ""
    property bool generating: false

    function applyData(data) {
        if (!data || typeof data !== "object")
            return;
        if (typeof data.image === "string")
            root.cachedImage = data.image;
        if (data.bar) {
            if (typeof data.bar.leftLight === "boolean") root.topLeftIsLight = data.bar.leftLight;
            if (typeof data.bar.centerLight === "boolean") root.topCenterIsLight = data.bar.centerLight;
            if (typeof data.bar.rightLight === "boolean") root.topRightIsLight = data.bar.rightLight;
        }
        if (data.dark) {
            if (data.dark.accent) root.darkAccent = data.dark.accent;
            if (data.dark.onAccent) root.darkOnAccent = data.dark.onAccent;
            if (data.dark.tint) root.darkTint = data.dark.tint;
        }
    }

    function sync(imgPath) {
        if (!imgPath || !root.hydrated)
            return;
        if (imgPath === root.cachedImage)
            return;
        if (root.generating) {
            root.pendingImage = imgPath;
            return;
        }
        root.generating = true;
        const scr = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
        const w = String(Math.max(3, Math.round(scr ? scr.width : 1920)));
        const h = String(Math.max(32, Math.round(scr ? scr.height : 1080)));
        generator.command = ["python3", "-c", root.pyScript, imgPath, root.cachePath, w, h];
        generator.running = true;
    }

    readonly property string pyScript:
        "import json,os,subprocess,sys,tempfile\n" +
        "img,out,w,h=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])\n" +
        "def is_light(r,g,b):\n" +
        "  lin=[(v/255.0)/12.92 if (v/255.0)<=0.04045 else (((v/255.0)+0.055)/1.055)**2.4 for v in (r,g,b)]\n" +
        "  lum=0.2126*lin[0]+0.7152*lin[1]+0.0722*lin[2]\n" +
        "  return (lum+0.05)/(0.00872+0.05) > (0.95597+0.05)/(lum+0.05)\n" +
        "bar=None\n" +
        "tmp_img=None\n" +
        "mat_src=img\n" +
        "try:\n" +
        "  from PIL import Image\n" +
        "  with Image.open(img) as im:\n" +
        "    im.draft('RGB',(960,600))\n" +
        "    im=im.convert('RGB')\n" +
        "    iw,ih=im.size\n" +
        "    sc=max(w/iw,h/ih)\n" +
        "    sw,sh=iw*sc,ih*sc\n" +
        "    ox=max(0.0,(sw-w)*0.5/sc)\n" +
        "    oy=max(0.0,(sh-h)*0.5/sc)\n" +
        "    strip=im.crop((ox,oy,ox+w/sc,oy+32.0/sc)).resize((3,1),Image.Resampling.BILINEAR)\n" +
        "    p0,p1,p2=strip.getpixel((0,0)),strip.getpixel((1,0)),strip.getpixel((2,0))\n" +
        "    bar={'leftLight':is_light(*p0),'centerLight':is_light(*p1),'rightLight':is_light(*p2)}\n" +
        "    sm=min(1.0,448.0/max(iw,ih))\n" +
        "    mw,mh=max(1,int(round(iw*sm))),max(1,int(round(ih*sm)))\n" +
        "    small=im.resize((mw,mh),Image.Resampling.BILINEAR) if sm<1.0 else im\n" +
        "    fd,tmp_img=tempfile.mkstemp(suffix='.ppm',prefix='qs-mat-')\n" +
        "    os.close(fd)\n" +
        "    small.save(tmp_img)\n" +
        "    mat_src=tmp_img\n" +
        "except Exception:\n" +
        "  bar=None\n" +
        "try:\n" +
        "  raw=subprocess.check_output(['matugen','image',mat_src,'--mode','dark','--type','scheme-content','--source-color-index','0','--quiet','--json','hex'])\n" +
        "finally:\n" +
        "  if tmp_img and os.path.exists(tmp_img):\n" +
        "    os.remove(tmp_img)\n" +
        "c=json.loads(raw)['colors']\n" +
        "if bar is None:\n" +
        "  vf=f'scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},crop={w}:32:0:0,scale=3:1'\n" +
        "  px=subprocess.check_output(['ffmpeg','-loglevel','error','-i',img,'-vf',vf,'-f','rawvideo','-pix_fmt','rgb24','-'])\n" +
        "  bar={'leftLight':is_light(px[0],px[1],px[2]),'centerLight':is_light(px[3],px[4],px[5]),'rightLight':is_light(px[6],px[7],px[8])}\n" +
        "data={'image':img,'bar':bar,'dark':{'accent':c['primary']['dark']['color'],'onAccent':c['on_primary']['dark']['color'],'tint':c['surface_container']['dark']['color']}}\n" +
        "os.makedirs(os.path.dirname(out),exist_ok=True)\n" +
        "tmp=out+'.tmp'\n" +
        "open(tmp,'w').write(json.dumps(data))\n" +
        "os.replace(tmp,out)\n" +
        "print(json.dumps(data))\n"

    readonly property Connections wpWatch: Connections {
        target: WallpaperService
        function onCurrentChanged() { root.sync(WallpaperService.current); }
    }

    readonly property Process cacheLoader: Process {
        command: ["sh", "-c", "cat \"" + root.cachePath + "\" 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text || "{}");
                    root.applyData(parsed);
                } catch (e) {}
                root.hydrated = true;
                root.sync(WallpaperService.current);
            }
        }
        Component.onCompleted: running = true
    }

    readonly property Process generator: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.applyData(JSON.parse(text.trim()));
                } catch (e) {}
            }
        }
        onExited: {
            root.generating = false;
            if (root.pendingImage !== "") {
                const next = root.pendingImage;
                root.pendingImage = "";
                root.sync(next);
            }
        }
    }
}
