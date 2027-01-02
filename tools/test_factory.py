import sys; sys.path.insert(0,'tools')
import lupa.luajit21 as l
from test import MOCK
S=open('factory.lua').read(); bad=0
def ok(c,m):
    global bad; print(('PASS ' if c else 'FAIL ')+m); bad+=not c
W=r'''
C={} U={} answers={} out={} term.write=function() end calls=0
write=function(s) out[#out+1]=s end read=function() return table.remove(answers,1) end
local function tick() calls=calls+1 local i=os.startTimer(0.05) repeat local e,x=os.pullEvent() until e=='timer' and x==i end
function farm(n,c) local t={} C['projecte:condenser_mk2_'..n]=t for s=43,42+c do t[s]={name='minecraft:blaze_rod',damage=0,count=64} end t.farm=true end
function maker(n) C['projecte:condenser_mk2_'..n]={emc=0} end
function unitn(n,name,c) U['industrialforegoing:black_hole_unit_'..n]={item=name and {name=name,damage=0,count=c}} end
COST=6510
function world() for _,t in pairs(C) do if t.farm then for s=43,84 do t[s]={name='minecraft:blaze_rod',damage=0,count=64} end elseif t.emc then
  for s=1,42 do if t[s] then t.emc=t.emc+t[s].count t[s]=nil end end
  while t.emc>=COST do t.emc=t.emc-COST for s=43,84 do if not t[s] then t[s]={name='projecte:rm_furnace',damage=0,count=1} break elseif t[s].count<64 then t[s].count=t[s].count+1 break end end end end end end
peripheral={getNames=function() local r={'left'} for n in pairs(C) do r[#r+1]=n end for n in pairs(U) do r[#r+1]=n end return r end,isPresent=function(n) return (C[n] or U[n])~=nil end,
call=function(n,m,a,b) tick() local c,u=C[n],U[n]
 if m=='list' then if u then return u.item and {{name=u.item.name,damage=0,count=u.item.count}} or {} end local r={} for s=1,84 do if c[s] then r[s]={name=c[s].name,damage=0,count=c[s].count} end end return r end
 if m=='pushItems' then assert(b>=43,'took from input') local i=c[b] if not i then return 0 end
  if U[a] then local t=U[a] if t.item and t.item.name~=i.name then return 0 end local k=i.count t.item=t.item or {name=i.name,damage=0,count=0} t.item.count=t.item.count+k c[b]=nil return k end
  for s=1,42 do if not C[a][s] then local k=i.count C[a][s]={name=i.name,damage=0,count=k} c[b]=nil return k end end return 0 end error(m) end}
'''
def new():
    L=l.LuaRuntime(encoding='latin1'); L.eval('function(s) return loadstring(s)(51,19) end')(MOCK); L.execute(W); L.execute(SCR); return L,L.globals()
SCR=r'''
colours={black=1,white=2,lightGrey=3,yellow=4,lime=5,green=6,red=9,grey=7,orange=8} S={} local cx,cy=1,1 local function put(s) s=tostring(s) S[cy]=S[cy] or {} for i=1,#s do S[cy][cx]=s:sub(i,i) cx=cx+1 end end
term.clear=function() S={} end term.setCursorPos=function(x,y) cx,cy=x,y end term.write=put term.setTextColour=function(c) assert(c,'colour') end term.setBackgroundColour=function(c) assert(c,'colour') end
local op=print print=function(...) op(...) put((...)) cx,cy=1,cy+1 end
function screen() local o={} for y=1,19 do local l='' for x=1,51 do l=l..(S[y] and S[y][x] or ' ') end o[y]=l end return table.concat(o,'\n') end
'''
def rods(g,n): return sum(v.count for k,v in g.C['projecte:condenser_mk2_%d'%n].items() if isinstance(k,int))
def go(L,g,sec,refill=True):
    for _ in range(sec):
        g.step(1)
        if refill: g.world()
def text(g): return g.screen()
L,g=new()
for n in range(218,236): g.farm(n,42)
g.maker(239); g.unitn(1,'ic2:x',5); g.unitn(2)
for a in ('5','218','239'): L.execute(f"answers[#answers+1]='{a}'")
g.start(S); go(L,g,60)
T='\n'.join(g.logs.values()); ok('no condenser with number 5' in T and '218 makes blaze rods' in T,'setup refuses wrong numbers'); ok('239: nothing yet' in T,'setup lists the empty condenser')
ok('Farms          18 make' in text(g),'finds 18 farms')
ok(g.U['industrialforegoing:black_hole_unit_2'].item.name=='projecte:rm_furnace' and g.U['industrialforegoing:black_hole_unit_1'].item.count==5,'furnaces go to a free unit, other unit untouched')
c=g.calls; go(L,g,100); print('calls per second',(g.calls-c)/100); ok((g.calls-c)/100<14,'light on the server'); go(L,g,600); import re; t=text(g); print(t); pm=float(re.search(r'Per minute +([\d.]+)',t).group(1)); rs=int(re.search(r'Rods +([\d,]+)',t).group(1).replace(',','')); ok(abs(pm-rs*60/6510)<.35,'rates agree'); ok('k per second' in t,'EMC shown')
L2,h=new(); h.farm(1,14); h.maker(2); h.unitn(1); L2.execute("answers={'2'}"); h.start(S); go(L2,h,60,False); ok(rods(h,1)==640,'leaves 10 stacks in the farm'); ok('1 running low' in text(h),'says when a farm runs low')
L4,f=new(); [f.farm(n,42) for n in range(1,7)]; f.maker(9); f.unitn(1); L4.execute("answers={'9'}"); f.start(S)
# farms 1-5 make 30/s, farm 6 only 5/s
L4.execute(r'''function world() for n,t in pairs(C) do if t.farm then local left=n:match('_6$') and 5 or 30 for s=43,84 do t[s]=t[s] or {name='minecraft:blaze_rod',damage=0,count=0} local a=math.min(left,64-t[s].count) t[s].count=t[s].count+a left=left-a if t[s].count==0 then t[s]=nil end end elseif t.emc then for s=1,42 do t[s]=nil end end end end''')
go(L4,f,400); print(text(f)); ok('Limited by     the farms' in text(f),'sees that the farms are the limit')
L4.execute("events[#events+1]={'char','f'}"); go(L4,f,2); t=text(f); print(t); R={int(a):int(b) for a,b in re.findall(r'(\d+) +\d+st >?(\d+)/s',t)}; print(R)
ok(all(25<=R[n]<=35 for n in range(1,6)) and 3<=R[6]<=8,'measures each farm, finds the slow one'); L4.execute("events[#events+1]={'char','f'}"); go(L4,f,2); ok('FACTORY' in text(f),'F goes back')
L5,k=new(); [k.farm(n,42) for n in range(1,19)]; k.maker(99); k.unitn(1); L5.execute("files['.factory']='{speed=20,goal=5000}' answers={'99'}")
L5.execute(r'''function world() for _,t in pairs(C) do if t.farm then for s=43,84 do t[s]={name='minecraft:blaze_rod',damage=0,count=64} end end end end
local eat=0 local st=step function step(d) return st(d) end''')
# the real condenser eats one stack per tick
L5.execute(r'''function bite() local t=C['projecte:condenser_mk2_99'] for s=1,42 do if t[s] then t.emc=t.emc+t[s].count t[s]=nil break end end while t.emc>=COST do t.emc=t.emc-COST for s=43,84 do if not t[s] then t[s]={name='projecte:rm_furnace',damage=0,count=1} break elseif t[s].count<64 then t[s].count=t[s].count+1 break end end end end''')
k.start(S)
for z in range(400*20):
    k.step(.05); k.bite()
    if z%20==0: k.world()
t=text(k); print(t); rs=int(re.search(r'Rods +([\d,]+)',t).group(1).replace(',','')); ok(1100<=rs<=1290,f'speed 20 reaches the condenser limit ({rs}/s)'); ok('the furnace condenser' in t,'says what limits it')
# several condensers, each eating one stack per tick
BITE=r'''function bite() for n,t in pairs(C) do if t.emc and not t.dead then for s=1,42 do if t[s] then t.emc=t.emc+t[s].count t[s]=nil break end end while t.emc>=COST do t.emc=t.emc-COST for s=43,84 do if not t[s] then t[s]={name=t.makes or 'projecte:rm_furnace',damage=0,count=1} break elseif t[s].count<64 then t[s].count=t[s].count+1 break end end end end end end
function world() for _,t in pairs(C) do if t.farm then local left=RATE for s=43,84 do t[s]=t[s] or {name='minecraft:blaze_rod',damage=0,count=0} local a=math.min(left,64-t[s].count) t[s].count=t[s].count+a left=left-a if t[s].count==0 then t[s]=nil end end end end end'''
def multi(makers,rate,sec,cfgs,ans='',pre=''):
    M,m=new(); [m.farm(n,42) for n in range(218,248)]; [m.maker(x) for x in makers]; m.unitn(1)
    M.execute(f"RATE={rate} files['.factory']='{cfgs}' answers={{'{ans}'}}"); M.execute(BITE); M.execute(pre); m.start(S)
    for z in range(sec*20):
        m.step(.05); m.bite()
        if z%20==0: m.world()
    return M,m
num=lambda t,w: float(re.search(w+r' +([\d.,]+)',t).group(1).replace(',',''))
for k,rate,lo,hi,why in ((2,90,2250,2570,'furnace condensers'),(3,90,2450,2960,'the farms'),(3,200,3300,3850,'furnace condensers'),(6,400,4000,7700,'')):
    mk=list(range(248,248+k)); M,m=multi(mk,rate,400,'{speed=20,goal=50000,maker="projecte:condenser_mk2_248"}' if 0 else '{speed=20,goal=50000}',' '.join(map(str,mk))); t=text(m); print(t); x=num(t,'Rods')
    ok(lo<=x<=hi and why in t,f'{k} condensers, farms at {rate}/s: {x:.0f} rods/s, limited by {why or "see above"}')
    each=[sum(1 for _ in [0])]; ok(abs(num(t,'Per minute')-x*60/6510)<1,'furnaces match the rods')
M,m=multi([248],200,60,'{speed=20,goal=5000,maker="projecte:condenser_mk2_248",product={name="projecte:rm_furnace",damage=0}}'); ok('248: 1.' in text(m),'old settings keep working without setup')
M,m=multi([248,249,250],200,120,'{speed=20,goal=5000}','248 249 250',"C['projecte:condenser_mk2_249'].makes='minecraft:dirt'"); t=text(m); print(t); ok('Condenser 249 makes dirt' in t and m.U['industrialforegoing:black_hole_unit_1'].item.name=='projecte:rm_furnace','wrong target is reported, the others go on')
M.execute("C['projecte:condenser_mk2_250']=nil C['projecte:condenser_mk2_249'].makes=nil for s=43,84 do C['projecte:condenser_mk2_249'][s]=nil end"); b=m.U['industrialforegoing:black_hole_unit_1'].item.count
for z in range(1200):
    m.step(.05); m.bite()
    if z%20==0: m.world()
t=text(m); print(t); ok('250 is missing' in t and m.U['industrialforegoing:black_hole_unit_1'].item.count>b+15,'a broken condenser does not stop the others')
# ---------- monitor ----------
MON=r'''MW,MH=158,76 mon={} G={} rowsSent=0 local cx,cy,sc=1,1,1
colours.cyan=10 mon.setTextScale=function(x) sc=x G={} scales=(scales or 0)+1 events[#events+1]={'monitor_resize','left'} end mon.getSize=function() return math.floor(MW*.5/sc),math.floor(MH*.5/sc) end mon.setCursorPos=function(x,y) cx,cy=x,y end
mon.setPaletteColour=function(c,v) assert(c and v) end mon.blit=function(t,f,b) assert(#t==#f and #t==#b and #t==(mon.getSize()),'blit') rowsSent=rowsSent+1 G[cy]={t,f,b} end
peripheral.getType=function(n) if n=='left' then return 'monitor' end if n=='monitor_7' then return 'monitor' end end
peripheral.wrap=function(n) assert(n=='left','took the storage monitor') return mon end
for _,t in pairs(C) do if t.farm then t.rate=30+#tostring(t)%3*35 end end'''
def rows(m): return [m.G[y] for y in range(1,(m.mon.getSize())[1]+1)]
def mt(m): return '\n'.join(r[1] for r in rows(m))
def pos(m,w):
    for y,r in enumerate(rows(m),1):
        if w in r[1]: return r[1].index(w)+1+len(w)//2,y
    raise SystemExit('not on monitor: '+w+'\n'+mt(m))
def spin(m,sec):
    for z in range(int(sec*20)):
        m.step(.05); m.bite()
        if z%20==0: m.world()
def tap(M,m,w,sec=.3): M.execute("events[#events+1]={'monitor_touch','left',%d,%d}"%pos(m,w)); spin(m,sec)
def png(m,f):
    from PIL import Image,ImageDraw,ImageFont
    P={'f':'#11151B','7':'#2A323D','8':'#94A0AE','0':'#F0F3F6','5':'#5BD075','d':'#2C8C48','e':'#E05555','1':'#F0A040','4':'#F5C842','9':'#38A8C8'}
    R=rows(m); w=len(R[0][1]); i=Image.new('RGB',(w*12,len(R)*18)); d=ImageDraw.Draw(i); ft=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',17)
    for y,r in enumerate(R):
        for x in range(w):
            c=r[1][x]; d.rectangle([x*12,y*18,x*12+11,y*18+17],fill=P[r[3][x]])
            if c in '\x8f\x83': d.rectangle([x*12,y*18,x*12+11,y*18+(11 if c=='\x8f' else 5)],fill=P[r[2][x]])
            elif c!=' ': d.text((x*12+1,y*18-1),c,font=ft,fill=P[r[2][x]])
    i.save(f)
for size in ((158,76),(114,48),(328,162)):
    mk=list(range(248,262)); M,m=multi(mk,90,1,'{speed=20,goal=5000}',' '.join(map(str,mk[:3])),MON.replace('158,76','%d,%d'%size)); m.G and spin(m,500)
    n=(m.mon.getSize())[0]; tag=f'{n}w'; t=mt(m); ok('In storage' in t and 'Limited by' in t and 'the farms' in t,tag+' overview')
    png(m,f'/tmp/o{n}.png'); k=m.rowsSent; spin(m,10); print('rows sent per second',(m.rowsSent-k)/10)
    if size[0]==158:
        c=m.calls; spin(m,20); print('moves and looks per second, 3 condensers:',(m.calls-c)/20)
    tap(M,m,'+1k'); ok('of 6,000' in mt(m) and '6000' in m.files['.factory'],tag+' goal by tap')
    x,y=pos(m,'Speed'); M.execute(f"events[#events+1]={{'monitor_touch','left',{x+6},{y}}}"); spin(m,.3); ok('19' in rows(m)[y-1][1][x:],tag+' speed by tap')
    tap(M,m,'ON',3); b=m.U['industrialforegoing:black_hole_unit_1'].item.count; spin(m,20); ok('Paused' in mt(m) and m.U['industrialforegoing:black_hole_unit_1'].item.count<=b+3,tag+' off'); tap(M,m,'OFF',5); ok('Making furnaces' in mt(m),tag+' on')
    tap(M,m,'Farms '); t=mt(m); ok('30 farms make' in t and 'stacks' in t,tag+' farms page'); png(m,f'/tmp/f{n}.png')
    if re.search(r' 1/\d',t): tap(M,m,' > '); ok('2/' in mt(m),tag+' next page')
    M.execute("farm(300,42) events[#events+1]={'monitor_touch','left',%d,%d}"%pos(m,'Find new')); spin(m,6); ok('31 farms' in mt(m),tag+' finds a new farm')
    tap(M,m,'Condensers',2); t=mt(m); ok('3 furnace condensers' in t and '251' in t and 'nothing yet' in t,tag+' condensers page')
    tap(M,m,'251',60); t=mt(m); ok('4 furnace condensers' in t and '_251' in m.files['.factory'],tag+' adds a condenser by tap'); png(m,f'/tmp/c{n}.png')
    tap(M,m,'249',5); ok('3 furnace condensers' in mt(m) and '_249' not in m.files['.factory'],tag+' removes one by tap')
    if size[0]==158:
        c=m.scales; spin(m,30); ok(m.scales==c,'does not search for the monitor again and again'); good=0
        for z in range(60):
            a,w=(('Farms ','farms make'),('Condensers','Tap one'),('Overview','Limited by'))[z%3]; spin(m,.35); tap(M,m,a,.1); good+=w in mt(m)
        ok(good==60,f'every single tap works ({good} of 60)')
        M.execute("MW,MH=114,57 events[#events+1]={'monitor_resize','left'}"); spin(m,4); ok((m.mon.getSize())[0]==114 and len(rows(m)[0][1])==114 and 'Overview' in mt(m),'survives a smaller monitor')
M,m=multi(mk,90,300,'{speed=20,goal=50000}',' '.join(map(str,mk))); c=m.calls; spin(m,20); t=text(m); print(t); print('calls per second, 14 condensers:',(m.calls-c)/20); ok(num(t,'Rods')>=2450 and 'the farms' in t,'14 condensers share 30 farms evenly')
L3,q=new(); [q.farm(n,42) for n in (1,2,3)]; q.maker(9); q.unitn(4,'projecte:rm_furnace',998); q.unitn(5); L3.execute("answers={'9'}"); q.start(S); go(L3,q,200)
n=q.U['industrialforegoing:black_hole_unit_4'].item.count; ok(1000<=n<=1003 and q.U['industrialforegoing:black_hole_unit_5'].item is None and 'Goal reached' in text(q),f'uses the existing unit and stops at the goal ({n})')
m=text(q); print(m); go(L3,q,60); ok('Goal reached' in text(q) and q.U['industrialforegoing:black_hole_unit_4'].item.count==n,'rests'); L3.execute("events[#events+1]={'terminate'}"); 
try: r=q.step(2)
except Exception as e: r='dead' if 'Terminated' in str(e) else str(e)
ok(r=='dead','Ctrl+T stops')
print('FAILED',bad); print(text(g))
