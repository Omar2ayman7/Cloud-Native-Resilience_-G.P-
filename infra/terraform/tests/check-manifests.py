"""Contract checks on real Helm/Kustomize output; does not connect to a cluster."""
import json
import re
import sys
from pathlib import Path
import yaml

rendered = Path(sys.argv[1])
repo = Path(__file__).resolve().parents[3]
def docs(name):
    return [x for x in yaml.safe_load_all((rendered / f'{name}.yaml').read_text()) if x]
def kind(items, name):
    return [x for x in items if x['kind'] == name]

app = docs('freshcart')
deployments = kind(app, 'Deployment')
assert len(deployments) == 7
release = json.loads((repo / 'deploy/release.json').read_text())['images']
assert len(release) == 7
for deployment in deployments:
    c = deployment['spec']['template']['spec']['containers'][0]
    name = deployment['metadata']['name'].removesuffix('-deployment')
    assert c['image'] == release[name], f'{name}: overlay lost the promoted image'
    assert re.search(r'@sha256:[a-f0-9]{64}$', c['image'])
    assert c['resources']['requests']['cpu'] and c['readinessProbe'] and c['livenessProbe']
    keys = {e['valueFrom']['secretKeyRef']['key'] for e in c.get('env', []) if 'secretKeyRef' in e.get('valueFrom', {})}
    if name in ['frontend', 'gateway']:
        assert not keys
    if name == 'product':
        assert keys == {'SUPABASE_SERVICE_ROLE_KEY'}
    if name in ['auth', 'cart', 'order', 'payment']:
        assert keys == {'JWT_SECRET', 'SUPABASE_SERVICE_ROLE_KEY'}
hpas = kind(app, 'HorizontalPodAutoscaler')
assert len(hpas) == 7
assert all(x['spec']['minReplicas'] == 1 and x['spec']['maxReplicas'] == 3 and x['spec']['metrics'][0]['resource']['target']['averageUtilization'] == 70 for x in hpas)
ingress = kind(app, 'Ingress')[0]['spec']
assert ingress['ingressClassName'] == 'traefik'
assert ingress['rules'][0]['host'] == 'freshcart-store.duckdns.org'
paths = {x['path']: x['backend']['service']['port']['number'] for x in ingress['rules'][0]['http']['paths']}
assert paths == {'/api': 3000, '/': 4000}
config = next(x['data'] for x in kind(app, 'ConfigMap') if x['metadata']['name'] == 'freshcart-config')
assert config['PAYMENT_PROVIDER'] == 'mock'
assert config['FRONTEND_ORIGIN'] == 'https://' + ingress['rules'][0]['host']
for name in ['freshcart', 'monitoring', 'loki', 'alloy']:
    for service in kind(docs(name), 'Service'):
        assert service['spec'].get('type', 'ClusterIP') == 'ClusterIP', service['metadata']['name']
        assert not any('nodePort' in p for p in service['spec'].get('ports', []))
loki = next(x for x in kind(docs('loki'), 'StatefulSet') if x['metadata']['name'] == 'loki')
pvc = loki['spec']['volumeClaimTemplates'][0]['spec']
assert pvc['storageClassName'] == 'local-path'
assert pvc['resources']['requests']['storage'] == '5Gi'
assert '72h' in (rendered / 'loki.yaml').read_text()
monitoring = docs('monitoring')
assert not kind(monitoring, 'PersistentVolumeClaim')
assert kind(monitoring, 'Prometheus')[0]['spec'].get('storage', {}) == {}
assert kind(monitoring, 'Alertmanager')[0]['spec'].get('storage', {}) == {}
assert not kind(docs('alloy'), 'ClusterRole')
for role in kind(docs('alloy'), 'Role'):
    assert role['metadata']['namespace'] == 'freshcart'
    assert all(set(r['verbs']) <= {'get', 'list', 'watch'} and set(r['resources']) <= {'pods', 'pods/log'} for r in role['rules'])
extra = docs('monitoring-extra')
monitor = kind(extra, 'ServiceMonitor')[0]
assert monitor['spec']['endpoints'][0]['interval'] == '15s'
capacity = next(x for x in kind(extra, 'PrometheusRule') if x['metadata']['name'] == 'freshcart-capacity')
rules = capacity['spec']['groups'][0]['rules']
assert len([x for x in rules if x['alert'] == 'FreshCartTargetAbsent']) == 6
assert any(x['alert'] == 'FreshCartDiskSpaceLow' for x in rules)
apps = [yaml.safe_load(f.read_text()) for f in (repo / 'deploy/aws/argocd').glob('*.yaml')]
assert len(apps) == 4
assert all(a['spec']['syncPolicy']['automated']['selfHeal'] and not a['spec']['syncPolicy']['automated']['prune'] for a in apps)
storage = list(yaml.safe_load_all((repo / 'deploy/aws/k3s/local-storage.yaml').read_text()))
sc = kind(storage, 'StorageClass')[0]
assert sc['metadata']['name'] == 'local-path' and sc['reclaimPolicy'] == 'Retain'
assert '/srv/freshcart/local-path' in (repo / 'deploy/aws/k3s/local-storage.yaml').read_text()
print('PASS: seven promoted services/HPAs; secret scoping; Traefik routes; private services; Loki PVC/retention; ephemeral metrics; Alloy RBAC; alert coverage; four Argo apps.')
