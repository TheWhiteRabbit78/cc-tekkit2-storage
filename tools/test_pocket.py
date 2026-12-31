# base and pocket as two simulated computers joined by a fake modem link
import sys; sys.path.insert(0,'tools'); import test as T
from test import *
P=open('pocket.lua').read(); RED=r'''
out={} rednet={open=function() end,send=function(id,m,p) out[#out+1]={textutils.serialize(m),p,id} end,broadcast=function(m,p) out[#out+1]={textutils.serialize(m),p,-1} end}
os.time=function() return 1 end
local gt=peripheral.getType peripheral.getType=function(n) if n=='back' then return 'modem' end return gt(n) end
local cl=peripheral.call peripheral.call=function(n,m,...) if n=='back' then return true end return cl(n,m,...) end
function recv(from,s,p) events[#events+1]={'rednet_message',from,loadstring('return '..s)(),p} end
'''
L,g=world(164,81); L.execute(RED); g.start(src)
Q=l.LuaRuntime(encoding='latin1'); Q.eval('function(s,a,b) return loadstring(s)(a,b) end')(MOCK,26,20); q=Q.globals(); Q.execute(RED)
Q.execute('''keys={backspace=14,delete=211,down=208,up=200,pageDown=209,pageUp=201} colours.white=1
for k,v in pairs{isColour=function() return true end,getSize=function() return W,H end,setPaletteColour=function(c,v) pal[c]=v end,setCursorPos=mon.setCursorPos,blit=mon.blit,setBackgroundColour=function() end,setTextColour=function() end} do term[k]=v end''')
DEF=dict(zip(range(16),(0xF0F0F0,0xF2B233,0xE57FD8,0x99B2F2,0xDEDE6C,0x7FCC19,0xF2B2CC,0x4C4C4C,0x999999,0x4C99B2,0xB266E5,0x3366CC,0x7F664C,0x57A64E,0xCC4C4C,0x111111)))
for i,v in DEF.items(): q.pal[2**i]=v
link=True; sent=0
def run(sec):
    global sent
    n=0
    while n<sec*10:
        g.step(.1); q.step(.1); n+=1
        for a,b,i in ((g,q,7),(q,g,9)):
            while len(list(a.out)):
                s,p,_=[a.out[1][k] for k in (1,2,3)]
                (L if a is g else Q).execute('table.remove(out,1)'); sent+=1
                if link: b.recv(i,s,p)
def ptxt(): return [q.screen[y][1] for y in range(1,21)]
def ev(*a): Q.eval("function(...) events[#events+1]={...} end")(*a)
def click(s,b=1,dx=0,t=2):
    hits=[(x.index(s)+1+dx,y+1) for y,x in enumerate(ptxt()) if s in x]; ev('mouse_click',b,*hits[0]); run(t)
def has(s): return any(s in x for x in ptxt())
def carried(): return sum(i.count for i in g.you.values() if i.dn=='Advanced Circuit')
q.start(P); run(5); T.shot(q,26,20,'private/p1.png'); print('\n'.join(ptxt()))
ok(has('Auto: ON') and has('Action Speed'),'pocket finds the base and lists items')
c=cnt(g,1); click('Advanced Circ'); ok(carried()==64 and cnt(g,1)==c-64 and has('Took 64x'),'left-click takes a stack'); ok(has('+64'),'shows what you carry'); T.shot(q,26,20,'private/p2.png')
click('Advanced Circ',2); ok(carried()==0 and cnt(g,1)==c and has('Stored 64x'),'right-click stores it')
click('Advanced Circ',2); ok(has("not carrying"),'right-click with nothing says so')
click(' 16 ',1,1); click('Advanced Circ'); ok(carried()==16,'amount 16 from the pocket'); click('Advanced Circ',2)
click('Auto: ON'); ok(has('Auto: OFF') and '["auto"]=false' in g.files['.storage_state'],'auto-take off from the pocket'); ok(any('Auto-take: OFF' in t for t in text(g,81)),'monitor shows it too'); click('Auto: OFF'); ok(has('Auto: ON'),'and back on')
for ch in 'solar': ev('char',ch)
run(1); ok(sum('Solar' in x for x in ptxt())==3 and not has('Magnet'),'search'); T.shot(q,26,20,'private/p3.png'); ev('key',211); run(1)
click('All mods'); T.shot(q,26,20,'private/p4.png'); click('ProjectRed'); ok(has('Item Resp') and not has('Magnet'),'mod filter'); T.shot(q,26,20,'private/p5.png')
click('ProjectRed'); click('All '); ev('mouse_scroll',1,5,8); run(1); ok(has('4-'),'wheel scrolls')
give(L,20,'minecraft:cobblestone',0,'Cobblestone',64); run(2); click('Learn new',t=5); ok(has('Learned 1 new'),'learn new from the pocket')
run(70); sent=0; run(120); a=sent; print('messages in 2 min idle',a); ok(a<60,'quiet when idle')
link=False; run(40); ok(has('No answer'),'says when the base is gone'); link=True; run(8); ok(not has('No answer'),'reconnects by itself')
g.recv(9,'{t="storeAll; error()"}','cc-storage'); g.recv(9,'"junk"','cc-storage'); g.recv(9,'{t="take",a="nope",n=1/0}','cc-storage'); run(2); click('Advanced Circ'); ok(carried()>0,'junk messages are ignored')
Q.execute("events[#events+1]={'terminate'}"); ok(q.step(1)=='dead','Ctrl+T stops cleanly')
print([x for x in list(g.logs.values()) if 'ERR' in x or 'rror' in x]); print('FAILED',T.bad)
