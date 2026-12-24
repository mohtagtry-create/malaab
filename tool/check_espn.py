import json, re, urllib.request as u
def get(url): return json.load(u.urlopen(url, timeout=30))
base='https://site.api.espn.com/apis/'
for s in re.findall(r"'([a-z]+\.[\w.]+)': \(", open('lib/football.dart').read()):
    try:
        d=get(base+f'site/v2/sports/soccer/{s}/scoreboard?dates=2026&limit=500')
        ev=d.get('events',[])
        print(s,'OK',len(ev),sorted({str(e.get('season',{}).get('slug')) for e in ev}))
    except Exception as x: print(s,'FAIL',x)
    try: print('  standings groups:',len(get(base+f'v2/sports/soccer/{s}/standings').get('children',[])))
    except Exception as x: print('  standings FAIL',x)
try:
    for i in get('https://sports.core.api.espn.com/v2/sports/soccer/leagues?limit=1000')['items']: print(i['$ref'].split('/leagues/')[1].split('?')[0])
except Exception as x: print('league list FAIL',x)
