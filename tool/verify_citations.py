# Checks every Bukhari and Muslim citation in assets/content against the full
# texts bundled in assets/sunnah: the cited hadith must share at least three
# meaningful words with the text it is cited for. Prints the ones that do not,
# for a person to check on dorar.net. Usage: python3 tool/verify_citations.py
import json,glob,re,collections,sys
import os
R=os.path.join(os.path.dirname(os.path.abspath(__file__)), '..') + '/'
MK=re.compile('[\u064B-\u065F\u0670\u0640\u06D6-\u06ED]')
def norm(t):
    t=MK.sub('',t)
    t=re.sub('[أإآٱ]','ا',t).replace('ى','ي').replace('ة','ه').replace('ؤ','و').replace('ئ','ي')
    return t
STOP=set(norm(w) for w in 'قال قالت الله رسول صلى عليه وسلم النبي عن من في على الى إلى ان أن كان كانت ثم هذا هذه ذلك التي الذي حدثنا اخبرنا أخبرنا حدثني رضي عنه عنها رواه وهو وهي فقال يقول يا ما لا لم لن قد بن ابن ابي أبي مع عند كل اذا إذا او أو بل هو هي هم انه إنه فإن فان ولا وما ومن وقال حتى بعد قبل له لها لهم منه منها به فيه فيها والله يوم ليس'.split())
def words(t):
    return set(w for w in re.findall('[\u0621-\u064A]+',norm(t)) if len(w)>=3 and w not in STOP)
def load(col):
    d=collections.defaultdict(str)
    for f in glob.glob(R+f'assets/sunnah/{col}/*.json'):
        for n,txt in json.load(open(f)): d[n]+=' '+txt
    return d
BOOK={'البخاري':load('bukhari'),'مسلم':load('muslim')}
W={k:{n:words(t) for n,t in v.items()} for k,v in BOOK.items()}
CIT=re.compile(r'(البخاري|مسلم)\s+(\d{1,5})')
OTHER=re.compile(r'(أبو داود|الترمذي|النسائي|ابن ماجه|مسند أحمد|أحمد|ابن حبان|الحاكم|الدارمي)\s+(\d{1,5})')
res=[];others=collections.Counter()
def visit(node,path,f):
    if isinstance(node,dict):
        strs=[v for v in node.values() if isinstance(v,str)]
        lists=[x for v in node.values() if isinstance(v,list) and v and all(isinstance(y,str) for y in v) for x in v]
        ctx=' '.join(strs+lists)
        for v in strs+lists:
            for m in CIT.finditer(v): res.append((f,path,m.group(1),int(m.group(2)),ctx))
            for m in OTHER.finditer(v): others[(m.group(1),m.group(2))]+=1
        for k,v in node.items():
            if isinstance(v,(dict,)) : visit(v,path+'/'+str(k),f)
            elif isinstance(v,list) and not all(isinstance(y,str) for y in v): visit(v,path+'/'+str(k),f)
    elif isinstance(node,list):
        for i,v in enumerate(node):
            if isinstance(v,str):
                for m in CIT.finditer(v): res.append((f,path+f'[{i}]',m.group(1),int(m.group(2)),v))
                for m in OTHER.finditer(v): others[(m.group(1),m.group(2))]+=1
            else: visit(v,path+f'[{i}]',f)
files=sys.argv[1:] or sorted(glob.glob(R+'assets/content/**/*.json',recursive=True))
for f in files:
    if '/sunnah/' in f: continue
    visit(json.load(open(f)),'',f.split('/')[-1])
bad=[];seen=set()
for f,p,book,n,ctx in res:
    key=(f,p,book,n)
    if key in seen: continue
    seen.add(key)
    hw=W[book].get(n)
    cw=words(CIT.sub('',ctx))
    if hw is None: bad.append((0,f,p,book,n,'NOT IN BOOK',ctx[:160])); continue
    inter=cw&hw
    score=len(inter)
    if score<3: bad.append((score,f,p,book,n,' '.join(sorted(inter)),ctx[:200]))
print('citations checked',len(seen),'flagged',len(bad),'other-book cites',len(others))
for b in sorted(bad,key=lambda x:(x[1],x[0])): print(b)
