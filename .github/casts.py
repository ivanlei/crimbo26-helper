"""Run the relay's buff decisions offline using a KoLmafia executable or jar."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

shop = (Path(__file__).resolve().parents[1] / 'relay/crimbo26_shop.ash').read_text()
# Exercise the actual cast loop with Mafia's real effect and modifier data.
# No account, game requests, store commands or saved preferences are needed.
loop = shop[shop.index('boolean buff_active('):shop.index('void boost(')]
loop += 'void run(shop_reply r) {\n'
loop += shop[shop.index('string casts = "";'):shop.index('int gap = required - r.level;')]
loop += 'reply(r, "shortfall", casts); }'
for source, stub in {
    'have_effect(buff)': 'duration[buff]',
    'have_skill(spell)': 'true',
    'my_mp()': '100',
    'ready_tool(spell)': 'true',
    'busy_in_game()': 'false',
    'maximize(mod_name, 0, 0, 0, "cast")': 'suggestions',
    'use_skill(1, spell)': 'invoke(spell)',
    'refresh_status()': 'sync_status()',
    'numeric_modifier(mod_name)': 'level',
}.items():
    if source not in loop:
        raise ValueError('Update cast fixture for ' + source)
    loop = loop.replace(source, stub)

fixture = """
record shop_reply {int level; boolean casts;};
record suggestion {skill skill; effect effect; int score;};
suggestion [int] suggestions;
int [effect] duration;
string kind = "sleaze";
string mod_name = "sleaze Resistance";
int required = 51;
string scenario;
int level;
int calls;
int refreshes;

boolean invoke(skill spell) {
    calls++;
    if (scenario == "failed") return false;
    if (spell == $skill[Elemental Saucesphere]) {
        level += 2;
    } else {
        duration[$effect[Scarysauce]] = 20;
        if (scenario == "falseResult" || scenario == "partial") level += 2;
    }
    return scenario != "falseResult";
}
boolean sync_status() {
    refreshes++;
    if (scenario == "lag") level += 2;
    return scenario != "offline";
}
void reply(shop_reply r, string state, string message) {
    print("RESULT " + scenario + " " + state + " " + r.level + " " + calls + " " + refreshes);
}
""" + loop + """
void main() {
    suggestions[0] = new suggestion($skill[Scarysauce], $effect[Scariersauce], 6);
    suggestions[1] = new suggestion($skill[Scarysauce], $effect[Scarysauce], 2);
    foreach i, test in split_string("lag failed offline falseResult flat prior strong partial", " ") {
        scenario = test;
        clear(duration);
        calls = 0;
        refreshes = 0;
        level = test == "partial" ? 47 : 49;
        if (test == "prior") duration[$effect[Scarysauce]] = 12;
        if (test == "strong") duration[$effect[Scariersauce]] = 12;
        if (test == "partial") suggestions[2] = new suggestion($skill[Elemental Saucesphere], $effect[Elemental Saucesphere], 2);
        run(new shop_reply(level,true));
    }
}
"""

expected = [
    'RESULT lag ready 51 1 1',
    'RESULT failed blocked 49 1 1',
    'RESULT offline blocked 49 1 1',
    'RESULT falseResult ready 51 1 1',
    'RESULT flat shortfall 49 1 1',
    'RESULT prior shortfall 49 0 0',
    'RESULT strong shortfall 49 0 0',
    'RESULT partial ready 51 2 0',
]
mafia = Path(sys.argv[1]).resolve(strict=True)
command = ['java', '-jar', str(mafia)] if mafia.suffix == '.jar' else [str(mafia)]
with tempfile.TemporaryDirectory() as home:
    scripts = Path(home) / '.kolmafia/scripts'
    scripts.mkdir(parents=True)
    (scripts / 'casts.ash').write_text(fixture)
    (scripts / 'check-casts.txt').write_text('call casts.ash\nexit\n')
    options = f'-Duser.home={home} -Djava.awt.headless=true -Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=1'
    run = subprocess.run(command + ['--CLI', 'check-casts.txt'], cwd=home,
                         env=dict(os.environ, HOME=home, JAVA_TOOL_OPTIONS=options),
                         stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=85)
    if run.returncode or [s for s in run.stdout.splitlines() if s.startswith('RESULT ')] != expected:
        sys.exit(run.stdout + run.stderr)
    print('PASS alternate effects, delayed status, partial gains and unconfirmed casts')
