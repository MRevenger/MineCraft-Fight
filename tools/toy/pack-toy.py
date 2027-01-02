from pathlib import Path
import json,re,zipfile,shutil
base=Path('distribution/toy')
out=base/'site/toy/fight'
tools=Path('tools/toy')
runtime=out/'index.js'
js=runtime.read_text(encoding='utf8')
if 'function _godot_js_os_shell_open(p_uri){window.open' in js:
    # The offline game never launches URLs, downloads files or evaluates JS.
    js=js.replace('window.open(GodotRuntime.parseString(p_uri),"_blank")','return 0')
    for name,following in [('_godot_js_eval','}var IDHandler='),('_godot_js_os_download_buffer','}function _godot_js_os_execute('),('_godot_js_websocket_create','}function _godot_js_websocket_destroy(')]:
        start=js.index('{',js.index('function '+name+'('))+1
        js=js[:start]+'return 0'+js[js.index(following,start):]
    js=js.replace('conn=new RTCPeerConnection(config)','return 0')
    js=re.sub(r'https://[^\s`>]+','',js)
    runtime.write_text(js,encoding='utf8')
if 'IDBFS.indexedDB().open(name,IDBFS.DB_VERSION)' in js:
    js=js.replace('IDBFS.indexedDB().open(name,IDBFS.DB_VERSION)','IDBFS.indexedDB().open("MRevenger-MineCraft-Fight"+name,IDBFS.DB_VERSION)')
    runtime.write_text(js,encoding='utf8')
assert 'MRevenger-MineCraft-Fight'+chr(34)+'+name' in js
# Mobile WebViews can expose streaming APIs but reject response cloning or
# streaming compilation. Use a single binary buffer and propagate startup errors.
if 'function getTrackedResponse(' in js:
    a=js.index('function getTrackedResponse(')
    b=js.index('function retry(',a)
    js=js[:a]+"""function loadFetch(file, tracker, fileSize) {
        const info = tracker[file] = {loaded:0,total:fileSize,done:false};
        return new Promise((resolve,reject) => {
            const request = new XMLHttpRequest();
            request.open('GET',file);
            request.responseType = 'arraybuffer';
            request.timeout = 90000;
            request.onprogress = e => { info.loaded = e.loaded; };
            request.onerror = request.ontimeout = request.onabort = () => reject(new Error(file+' download failed'));
            request.onload = () => {
                const bytes = request.response;
                if (request.status !== 200 || !bytes || (fileSize && bytes.byteLength !== fileSize))
                    return reject(new Error(file+' HTTP '+request.status+' or incomplete file'));
                info.loaded = bytes.byteLength;
                info.done = true;
                resolve(bytes);
            };
            request.send();
        });
    }
    """+js[b:]
    a=js.index("if (typeof (WebAssembly.instantiateStreaming)")
    b=js.index("r = null;",a)
    js=js[:a]+"WebAssembly.instantiate(r, imports).then(done).catch(rejectInit);"+js[b:]
    js=js.replace('getModuleConfig = function (loadPath, response)', 'getModuleConfig = function (loadPath, response, rejectInit)')
    a=js.index("const cloned = new Response(response.clone()")
    b=js.index(".then(function (module)",a)
    js=js[:a]+"return Godot(me.config.getModuleConfig(loadPath, response, reject))"+js[b:]
    a=js.index("module['initFS'](paths)")
    b=js.index('preloader.setProgressFunc',a)
    chain=js[a:b]
    end=chain.rindex('});',0,chain.rindex('});'))
    js=js[:a]+'return '+chain[:end]+'}).catch(reject);'+chain[end+3:]+js[b:]
    runtime.write_text(js,encoding='utf8')
assert 'rejectInit' in js and 'response.clone().body' not in js
# Single-threaded WebViews can present directly. Avoid the extra color buffer
# and failing framebuffer blits observed on WebKit.
create='var contextHandle=GL.createContext(canvas,contextAttributes)'
direct='contextAttributes.renderViaOffscreenBackBuffer=false;contextAttributes.preserveDrawingBuffer=true;'
if direct not in js:
    assert js.count(create)==1
    js=js.replace(create,direct+create)
    runtime.write_text(js,encoding='utf8')
for worklet in out.glob('*.worklet.js'):
    worklet.write_text(worklet.read_text(encoding='utf8').replace('https://godotengine.org','Godot Engine'),encoding='utf8')
shutil.copyfile(tools/'index.html',out/'index.html')
sizes={'./'+name:(out/name).stat().st_size for name in ['index.wasm','index.pck']}
(out/'start.js').write_text((tools/'start.js').read_text(encoding='utf8').replace('PACK_SIZES',json.dumps(sizes)),encoding='utf8')
credits='小球大战 · MineCraft Fight · MRevenger\n游戏资源致谢 InventivetalentDev/minecraft-assets、Owen1212055/mc-assets。\nNoto Sans SC (subset)\n'
for name in ['font-license.txt','LICENSE.txt','COPYRIGHT.txt']:
    credits+='\n'+(tools/'licenses'/name).read_text(encoding='utf8')+'\n'
(out/'credits.txt').write_text(credits,encoding='utf8')
names=['index.html','index.js','index.png','index.wasm','index.pck','index.audio.worklet.js','index.audio.position.worklet.js','start.js','credits.txt']
assert set(names)=={p.name for p in out.iterdir()}
archive=base/'minecraft-fight-toy-v0.7.0.zip'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for name in names:
        if name.endswith(('.html','.js')):
            data=(out/name).read_text(encoding='utf8')
            assert not re.search(r'\beval\s*\(',data)
            for flag in ['window.open','<iframe','_blank','https://','http://','new WebSocket(','new RTCPeerConnection(']:
                assert flag not in data,(name,flag)
        z.write(out/name,name)
with zipfile.ZipFile(archive) as z:
    assert z.testzip()==None and archive.stat().st_size<50000000
    print('ZIP',archive.stat().st_size,'unpacked',sum(f.file_size for f in z.infolist()),len(z.namelist()),'files')
    z.extractall(base/'verified/toy/minecraft-fight')