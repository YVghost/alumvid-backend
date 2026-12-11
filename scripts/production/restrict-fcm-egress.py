"""Run on the Docker host. Restricts only AlumVid Notifications, never other projects.
Reconciles container IP changes; install as a systemd service before enabling FCM.
"""
import json
import subprocess
import time
import sys

PROJECT = '8dxctljetbiy04uvo78rycfj'
CHAIN = 'ALUMVID_FCM'

def run(args, **kwargs):
    return subprocess.run(args, check=True, capture_output=True, text=True, **kwargs)

def rules(containers):
    def addresses(service):
        return {n['IPAddress'] for c in containers if c['Config']['Labels'].get('com.docker.compose.service') == service
                for n in c['NetworkSettings']['Networks'].values() if n.get('IPAddress')}
    clients = addresses('notificaciones-service')
    destinations = [(ip, port) for service, port in [('usuarios-service',8081), ('postgres-postgis',5432), ('fcm-egress-proxy',3128)] for ip in addresses(service)]
    result = []
    for ip in sorted(clients):
        # Replies to connections initiated by authenticated internal clients.
        result.append(f'-A {CHAIN} -s {ip} -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN')
        for dest, port in sorted(destinations):
            result.append(f'-A {CHAIN} -s {ip} -d {dest} -p tcp --dport {port} -j RETURN')
        result.append(f'-A {CHAIN} -s {ip} -j REJECT')
    result.append(f'-A {CHAIN} -j RETURN')
    return result

def reconcile():
    ids = run(['docker','ps','-q','--filter','label=com.docker.compose.project='+PROJECT]).stdout.split()
    containers = json.loads(run(['docker','inspect']+ids).stdout) if ids else []
    # Coolify injects a resource network even when Compose specifies private only.
    # Notifications keeps only internal networks; Firebase is reached through the proxy.
    for container in containers:
        if container['Config']['Labels'].get('com.docker.compose.service') != 'notificaciones-service':
            continue
        internal = []
        external = []
        for name in container['NetworkSettings']['Networks']:
            net = json.loads(run(['docker','network','inspect',name]).stdout)[0]
            (internal if net.get('Internal') else external).append(name)
        if not internal:
            raise RuntimeError('Notifications has no internal network; refuse network changes')
        for name in external:
            run(['docker','network','disconnect',name,container['Id']])
        if external:
            refreshed=json.loads(run(['docker','inspect',container['Id']]).stdout)[0]
            container['NetworkSettings']=refreshed['NetworkSettings']
    if any(n.get('GlobalIPv6Address') for c in containers if c['Config']['Labels'].get('com.docker.compose.service') == 'notificaciones-service' for n in c['NetworkSettings']['Networks'].values()):
        raise RuntimeError('Unexpected IPv6: refuse to enable FCM until IPv6 policy is configured')
    exists = subprocess.run(['iptables','-w','5','-nL',CHAIN], capture_output=True).returncode == 0
    if not exists: run(['iptables','-w','5','-N',CHAIN])
    content = '*filter\n-F '+CHAIN+'\n'+'\n'.join(rules(containers))+'\nCOMMIT\n'
    # Atomic update: no open interval while refreshing the rules.
    run(['iptables-restore','--wait','5','--noflush'],input=content)
    if subprocess.run(['iptables','-w','5','-C','DOCKER-USER','-j',CHAIN],capture_output=True).returncode:
        run(['iptables','-w','5','-I','DOCKER-USER','1','-j',CHAIN])
    return len(containers)

if __name__ == '__main__':
    while True:
        try:
            count = reconcile()
            if '--once' in sys.argv:
                print('FCM policy applied to AlumVid only; inspected containers:',count)
                break
        except Exception:
            print('FCM policy reconciliation failed; review service before enabling push.',file=sys.stderr,flush=True)
            if '--once' in sys.argv: raise SystemExit(1)
        time.sleep(5)
