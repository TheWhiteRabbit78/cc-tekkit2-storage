import sys,lupa.luajit21 as l
from PIL import Image
from keys import *
F=Image.open('private/bundle.png').crop((0,448,256,704)); src=open('storage.lua').read(); ICO=open('icons.lua').read()
SH=dict(x.split(':') for x in "Action Speed Upgrade:1040~Advanced Chip:1728~Advanced Circuit:2624~Basic Export Upgrade:4~Basic Import Upgrade:2~Centrifugal Extractor:1040~Magnet:1632~PESU:4~Red Katar:42~Solar Panel:8".split('~'))
MOCK=r'''
W,H=...; clock=0; events={}; timers={}; tid=0; calls=0; blits=0; files={}; logs={}
colours={black=32768}; colors=colours
function printError(e) logs[#logs+1]="ERR "..tostring(e) end
function print(...) local t={} for i=1,select('#',...) do t[i]=tostring(select(i,...)) end logs[#logs+1]=table.concat(t,' ') end
term={clear=function() end,setCursorPos=function() end,nativePaletteColour=function() return 0,0,0 end}
fs={exists=function(p) return files[p]~=nil end,open=function(p,m) if m=='r' then return {readAll=function() return files[p] end,close=function() end} end return {write=function(s) files[p]=s end,close=function() end} end}
local function ser(v) if type(v)=='table' then local s='{' for k,x in pairs(v) do s=s..'['..ser(k)..']='..ser(x)..',' end return s..'}' elseif type(v)=='string' then return string.format('%q',v) end return tostring(v) end
textutils={serialize=ser,unserialize=function(s) return loadstring('return '..s)() end}
os.clock=function() return clock end
os.startTimer=function(t) tid=tid+1 timers[tid]=clock+t return tid end
os.queueEvent=function(...) events[#events+1]={...} end
os.pullEventRaw=function(f) return coroutine.yield(f) end
os.pullEvent=function(f) local e={coroutine.yield(f)} if e[1]=='terminate' then error('Terminated',0) end return unpack(e) end
sleep=function(t) local i=os.startTimer(t) repeat local _,x=os.pullEvent('timer') until x==i end
local function run(lim,...) local co,fl={},{} for i,f in ipairs{...} do co[i]=coroutine.create(f) end local n=#co local live=n local ev={}
 while true do for i=1,n do local c=co[i] if c and (fl[i]==nil or fl[i]==ev[1] or ev[1]=='terminate') then local ok,p=coroutine.resume(c,unpack(ev)) if not ok then error(p,0) end fl[i]=p if coroutine.status(c)=='dead' then co[i]=nil live=live-1 if live<=lim then return i end end end end
 for i=1,n do if co[i] and coroutine.status(co[i])=='dead' then co[i]=nil live=live-1 if live<=lim then return i end end end ev={os.pullEventRaw()} end end
parallel={waitForAny=function(...) return run(select('#',...)-1,...) end,waitForAll=function(...) if select('#',...)==0 then return end return run(0,...) end}
-- world
units={} you={}
local function tick() calls=calls+1 local i=os.startTimer(0.05) repeat local e,x=os.pullEvent() until e=='timer' and x==i end
local function same(a,b) return a.name==b.name and a.damage==b.damage end
local function meta(i) return {displayName=i.dn,maxCount=i.max or 64,count=i.count,name=i.name} end
offline=false
local invh={list=function() tick() local r={} for s,i in pairs(you) do r[s]={name=i.name,damage=i.damage,count=i.count} end return r end,
 getItemMeta=function(s) tick() return you[s] and meta(you[s]) end,
 pushItems=function(u,s,lim) tick() local i=you[s] if not i then return 0 end local t=units[u] if t.item and not same(t.item,i) then return 0 end
  local n=math.min(i.count,lim or 64) if t.item then t.item.count=t.item.count+n else t.item={name=i.name,damage=i.damage,dn=i.dn,max=i.max,count=n} end i.count=i.count-n if i.count<=0 then you[s]=nil end return n end,
 pullItems=function(u,s,lim) tick() local t=units[u].item if not t then return 0 end local left=math.min(lim,t.count,t.max or 64) local got=0
  for k=1,36 do if left>0 then local y=you[k] local m=t.max or 64 if not y then local n=math.min(left,m) you[k]={name=t.name,damage=t.damage,dn=t.dn,max=t.max,count=n} left=left-n got=got+n
   elseif same(y,t) and y.count<m then local n=math.min(left,m-y.count) y.count=y.count+n left=left-n got=got+n end end end
  t.count=t.count-got if t.count==0 then units[u].item=nil end return got end}
screen={} pal={} cur={1,1}
mon={isColour=function() return true end,setTextScale=function() end,getSize=function() return W,H end,setPaletteColour=function(c,v) pal[c]=v end,setCursorPos=function(x,y) cur={x,y} end,blit=function(t,f,b) assert(#t==#f and #f==#b and #t==W) blits=blits+1 screen[cur[2]]={t,f,b} end,setBackgroundColour=function() end,clear=function() end,write=function() end}
peripheral={getNames=function() local r={'left','top','manipulator_1'} for n in pairs(units) do r[#r+1]=n end return r end,
 getType=function(n) return n=='left' and 'monitor' or 'x' end,wrap=function() return mon end,
 call=function(n,m,a) if n=='manipulator_1' then if offline then error('Player is not online',0) end return invh end local t=units[n].item tick()
  if m=='list' then return t and {{name=t.name,damage=t.damage,count=t.count}} or {} end if m=='getItemMeta' then return t and meta(t) end error('no method '..m) end}
function start(s) main=coroutine.create(assert(loadstring(s))) local ok,e=coroutine.resume(main) if not ok then error(e) end end
function step(sec) local stop=clock+sec while true do
  while events[1] do local e=table.remove(events,1) local ok,x=coroutine.resume(main,unpack(e)) if not ok then error(x) end if coroutine.status(main)=='dead' then return 'dead' end end
  local b,bt for i,t in pairs(timers) do if t<=stop and (not bt or t<bt or (t==bt and i<b)) then b,bt=i,t end end
  if not b then clock=stop return end clock=math.max(clock,bt) timers[b]=nil events[#events+1]={'timer',b} end end
function ntimers() local n=0 for _ in pairs(timers) do n=n+1 end return n end
'''
def world(W,H,items=None):
    L=l.LuaRuntime(encoding='latin1'); L.eval('function(s,a,b) return loadstring(s)(a,b) end')(MOCK,W,H); g=L.globals(); g.ICO=ICO; L.execute("shell={getRunningProgram=function() return 'cc-storage/storage.lua' end} fs.getDir=function() return 'cc-storage' end fs.combine=function(a,b) return a..'/'..b end dofile=function(p) assert(p=='/cc-storage/icons.lua') return assert(loadstring(ICO))() end")
    ks=[k for k in KEYS if k.split('|')[1] in OWNED]
    for i,k in enumerate(ks):
        m,n=k.split('|'); c=int(SH.get(n,900+i*37)); mx=1 if m=='projecte' else 64
        L.execute(f"units['industrialforegoing:black_hole_unit_{i}']={{item={{name='{m}:thing{i}',damage={i%5},dn=[[{n}]],count={c},max={mx}}}}}")
    extra=[('minecraft:iron_ingot','Iron Ingot',500),('minecraft:diamond','Diamond',120),('thermalfoundation:material','Enderium Ingot',12),('buildcraftcore:gear','Gold Gear',30),('railcraft:rail','High Speed Rail',64),('gravisuit:vajra','Vajra',9),('minecraft:dirt','A Really Long Item Name That Wraps',5)]
    for j,(a,n,c) in enumerate(extra): L.execute(f"units['industrialforegoing:black_hole_unit_{40+j}']={{item={{name='{a}',damage=0,dn='{n}',count={c}}}}}")
    for j,m in enumerate((0,4,5,6)): L.execute(f"units['industrialforegoing:black_hole_unit_{50+j}']={{item={{name='projectred-transportation:routing_chip',damage={m},dn='item.projectred.transportation.routingChip|{m}.name',count=1984}}}}")
    for j in range(7): L.execute(f"units['industrialforegoing:black_hole_unit_{60+j}']={{}}")
    return L,g
def shot(g,W,H,out):
    pal=[g.pal[2**i] for i in range(16)]; rgb=[((p>>16)&255,(p>>8)&255,p&255) for p in pal]; M=Image.new('RGB',(W*6,H*9)); A=F.getchannel('A')
    for y in range(1,H+1):
        r=g.screen[y]
        for x in range(W):
            n=ord(r[1][x]); f=rgb[int(r[2][x],16)]; b=rgb[int(r[3][x],16)]; M.paste(b,(x*6,(y-1)*9,x*6+6,y*9))
            if 128<=n<160:
                for j in range(5):
                    if n-128>>j&1: M.paste(f,(x*6+j%2*3,(y-1)*9+j//2*3,x*6+j%2*3+3,(y-1)*9+j//2*3+3))
            else: M.paste(f,(x*6,(y-1)*9),A.crop((1+n%16*8,1+n//16*11,7+n%16*8,10+n//16*11)))
    M.save(out)
def text(g,H): return [g.screen[y][1] for y in range(1,H+1)]
def find(g,H,s,nth=0):
    hits=[(t.index(s)+1,y+1) for y,t in enumerate(text(g,H)) if s in t]; return hits[nth]
def tap(L,g,xy,t=1.5): L.eval("function(x,y) events[#events+1]={'monitor_touch','left',x,y} end")(*xy); return g.step(t)
def give(L,slot,name,dmg,dn,c,mx=64): L.execute(f"you[{slot}]={{name='{name}',damage={dmg},dn='{dn}',count={c},max={mx}}}")
def cnt(g,u): t=g.units['industrialforegoing:black_hole_unit_%d'%u].item; return t and t.count
def ok(c,m): print(('PASS ' if c else 'FAIL ')+m); global bad; bad+=not c
bad=0
if __name__=='__main__':
    W,H=164,81; L,g=world(W,H)
    give(L,3,'ic2:thing0',0,'Magnet',10); give(L,12,'ic2:thing0',0,'Magnet',20); give(L,13,'minecraft:cobblestone',0,'Cobblestone',64); give(L,14,'minecraft:tripwire_hook',0,'Key',64)
    m0=cnt(g,0); g.start(src); g.step(4); shot(g,W,H,'private/big.png')
    ok(cnt(g,0)==m0+20,'auto-take stores main inventory only, hotbar stack stays'); ok(g.you[3] is not None and g.you[13] is not None and g.you[14] is not None,'hotbar, unknown item and crate key untouched')
    c1=cnt(g,1); x,y=find(g,H,'Advanced Circuit'); tap(L,g,(x,y-5),5); ok(cnt(g,1)==c1-64,'tap takes 64'); 
    ok(any('Store 64 (held)' in t for t in text(g,H)),'taken stack is held, not sucked back'); shot(g,W,H,'private/big2.png')
    give(L,15,'ic2:thing1',1,'Advanced Circuit',64); give(L,16,'ic2:thing1',1,'Advanced Circuit',30); g.step(3); ok(cnt(g,1)==c1+30 and sum(i.count for i in g.you.values() if i.dn=='Advanced Circuit')==64,'picked-up extras get stored, the taken 64 stay')
    c1=cnt(g,1)+64
    x,y=find(g,H,'Store 64 (held)'); tap(L,g,(x,y)); ok(cnt(g,1)==c1,'store strip returns it')
    tap(L,g,(find(g,H,' 16 ')[0]+1,3)); x,y=find(g,H,'Advanced Circuit'); tap(L,g,(x,y-5)); ok(cnt(g,1)==c1-16,'picker 16')
    tap(L,g,(find(g,H,'Next >')[0],H)); shot(g,W,H,'private/big_p2.png')
    x,y=find(g,H,'PESU'); tap(L,g,(x,y-4)); tap(L,g,(x,y-4)); i=[k for k in KEYS if k.split('|')[1] in OWNED].index('ic2|PESU'); ok(cnt(g,i)==1,'last one stays in unit'); tap(L,g,(find(g,H,'< Prev')[0],H))
    x,y=find(g,H,'Auto-take'); tap(L,g,(x,y)); give(L,20,'ic2:thing0',0,'Magnet',5); c=cnt(g,0); g.step(4); ok(cnt(g,0)==c,'auto-take off leaves items'); ok(any('Auto-take: OFF' in t for t in text(g,H)),'button shows OFF')
    x,y=find(g,H,'Store all'); tap(L,g,(x,y)); ok(cnt(g,0)==c+5 and g.you[3] is not None,'store all works, hotbar left')
    x,y=find(g,H,'Learn new'); tap(L,g,(x,y),3); ok(any('Cobblestone' in t for t in text(g,H)),'learn new adds cobblestone'); ok(g.you[14] is not None,'learn skips crate keys')
    x,y=find(g,H,' Logistics '); tap(L,g,(x+1,y)); ok(not any('Magnet' in t for t in text(g,H)) and any('Crafting' in t for t in text(g,H)),'mod filter'); shot(g,W,H,'private/filter.png')
    tap(L,g,(find(g,H,' ProjectRed ')[0]+1,2)); shot(g,W,H,'private/pr.png'); T=text(g,H); ok(all(any(q in t for t in T) for q in ('Item Responder','Item Extractor','Item Broadcaster','Item Stock Keeper')) and not any('?' in t for t in T),'routing chips named with icons')
    g.offline=True; g.step(3); ok(any("Can't reach your inventory" in t for t in text(g,H)),'offline message'); g.offline=False; g.step(6)
    n=g.ntimers(); b=g.blits; g.step(120); ok(g.ntimers()<=n+3,f'no timer leak ({n}->{g.ntimers()})'); ok(g.blits-b<10,f'idle screen updates {g.blits-b} in 2 min')
    st=g.files['.storage_state']; ok('["auto"]=false' in st,'state saved')
    for s in range(1,37): give(L,s,'x:y',s,'Junk',64)
    tap(L,g,(find(g,H,' All ')[0]+1,2)); x,y=find(g,H,'Advanced Circuit'); tap(L,g,(x,y-5)); ok(any('inventory is full' in t for t in text(g,H)),'full inventory message')
    L.execute("events[#events+1]={'terminate'}"); r=g.step(1); ok(r=='dead','Ctrl+T stops cleanly')
    W,H=79,38; L,g=world(W,H); g.start(src); g.step(4); shot(g,W,H,'private/small.png'); x,y=find(g,H,'More...'); tap(L,g,(x,y)); shot(g,W,H,'private/more.png')
    print(find(g,H,'(1)')); tap(L,g,find(g,H,'(1)')); ok(not any('Magnet' in t for t in text(g,H)),'More... filter')
    print('\n'.join(list(g.logs.values())[-14:])); print('FAILED',bad)
