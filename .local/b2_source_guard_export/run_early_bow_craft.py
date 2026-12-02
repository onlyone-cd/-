import os, secrets, subprocess, sys, tempfile
from pathlib import Path
sys.path.insert(0,str(Path('tools/a1_freeport').resolve()))
from check_b0_socket import wait_for_listener
project=Path('.local/raiderz_conversion/a1_map').resolve()
scripts=Path('.local/b2_source_guard_export').resolve()
base=[r'D:\Godot\Godot_v4.7.2-stable_win64_console.exe','--path',str(project),'--max-fps','120']
shared=['--play-field','--play-hunt-demo','--play-bow','--play-plains','--play-plains-source-quest','--play-plains-inland','--play-early-guide']
flags=['--b2-network','--b2-world','--b2-normal','--c1-tutorial','--c3-storage','--playable','--play-growth','--play-sword-first','--play-trial','--play-books','--play-flow-kits','--play-source-monster-stats']
key=secrets.token_hex(24)
log=Path('.local/early_bow_craft_server.log')
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
 with log.open('wb') as f:
  server=subprocess.Popen(base+['--headless','--script',str(scripts/'check_early_bow_craft_server.gd'),'--',*flags,*shared,'--b0-socket','server','0',str(Path(tmp)/'store.json'),key,secrets.token_hex(24)],stdout=f,stderr=subprocess.STDOUT)
 try:
  port=wait_for_listener(server,log)
  result=subprocess.run(base+['--resolution','1280x800','--script',str(scripts/'check_early_bow_craft_client.gd'),'--','--play-client',f'ws://127.0.0.1:{port}','--play-predict','--play-start-bow',*shared],env=dict(os.environ,YUANLIE_PLAY_KEY=key),timeout=38)
 finally:
  server.terminate()
  server.wait(timeout=5)
 trace=log.read_text(encoding='utf-8')
 print(trace[-2500:])
 sys.exit(int(result.returncode != 0 or 'S2C_CraftResult' not in trace or 'ERROR:' in trace))


