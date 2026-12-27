#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
patch_auto.py - patch uncensored para opencode-cli.exe, resiliente a versoes.

- Carrega TODOS os rulesets conhecidos (patch_opencode_264.py, patch_opencode.py)
  e aplica a UNIAO das regras: qualquer regra conhecida que for encontrada no
  binario (virgem) e patchada; qualquer ja patchada e confirmada; regras ausentes
  sao reportadas (nao bloqueiam as demais).
- Match por CONTEUDO (nao por offset). "expect" vira minimo informativo; o patch
  aplica TODAS as ocorrencias encontradas.
- Idempotente. Preserva tamanho do binario (padding por espacos). Nao altera nada
  se nenhuma regra casar.
- Se NENHUMA regra conhecida casar (nem virgem nem patched), sai com codigo 2
  (build novo/desconhecido -> precisa de regras novas).

Uso:
  python patch_auto.py check <opencode-cli.exe>
  python patch_auto.py apply <opencode-cli.exe> [--backup BAK] [--report R.json] [--output OUT.exe]
"""
from __future__ import annotations
import argparse, hashlib, json, os, shutil, sys, importlib.util

HERE = os.path.dirname(os.path.abspath(__file__))

def load_rules_from(path, var_name="RULES"):
    spec = importlib.util.spec_from_file_location(os.path.basename(path).replace('.py','') + '_mod', path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return getattr(mod, var_name), getattr(mod, 'ENC_MAP', {"ascii": "utf-8", "utf-16-le": "utf-16-le", "utf-8": "utf-8"})

def load_all_rules():
    rules = []
    enc_map = {"ascii": "utf-8", "utf-16-le": "utf-16-le", "utf-8": "utf-8"}
    seen = set()  # dedupe by (enc, old_text)
    for name in ("patch_opencode_264.py", "patch_opencode.py"):
        p = os.path.join(HERE, name)
        if not os.path.isfile(p):
            continue
        try:
            rs, em = load_rules_from(p)
            enc_map.update(em)
            for r in rs:
                key = (r.get('enc','ascii'), r['old'], r['new'])
                if key in seen:
                    continue
                seen.add(key)
                rr = dict(r)
                rr['_source'] = name
                rules.append(rr)
        except Exception as e:
            print("WARN: nao foi possivel carregar %s: %s" % (name, e), file=sys.stderr)
    return rules, enc_map

def sha256_file(path, chunk=8*1024*1024):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        while True:
            b = f.read(chunk)
            if not b: break
            h.update(b)
    return h.hexdigest()

def build_rule(rule, enc_map):
    codec = enc_map[rule["enc"]]
    old_b = rule["old"].encode(codec)
    new_b = rule["new"].encode(codec)
    if len(new_b) > len(old_b):
        raise ValueError("regra %s: new(%d) > old(%d)" % (rule["id"], len(new_b), len(old_b)))
    pad = len(old_b) - len(new_b)
    if rule["enc"] == "utf-16-le":
        if pad % 2: raise AssertionError("padding impar UTF-16 em %s" % rule["id"])
        pad_b = " ".encode(codec) * (pad // 2)
    else:
        pad_b = b" " * pad
    new_b = new_b + pad_b
    assert len(new_b) == len(old_b)
    return {"id": rule["id"], "desc": rule.get("desc",""), "enc": rule["enc"],
            "old_b": old_b, "new_b": new_b, "expect": rule.get("expect",1),
            "old_len": len(old_b), "new_text_len": len(rule["new"].encode(codec)), "pad": pad,
            "_source": rule.get('_source','')}

def find_all(data, needle):
    out=[]; start=0
    while True:
        i=data.find(needle, start)
        if i < 0: break
        out.append(i); start=i+1
    return out

def scan(data, rules, enc_map):
    built = [build_rule(r, enc_map) for r in rules]
    results = []
    counts = {"virgem":0,"patched":0,"mixed":0,"absent":0}
    for r in built:
        oh = find_all(data, r["old_b"])
        nh = find_all(data, r["new_b"])
        if len(oh) > 0 and len(nh) == 0:
            st = 'virgem'
        elif len(oh) == 0 and len(nh) > 0:
            st = 'patched'
        elif len(oh) > 0 and len(nh) > 0:
            st = 'mixed'
        else:
            st = 'absent'
        counts[st] += 1
        results.append({"r": r, "old": oh, "new": nh, "status": st})
    return results, counts

def print_scan(results, counts, label=""):
    for it in results:
        r = it["r"]; st = it["status"]
        mark = "OK" if st in ("virgem","patched") else ("WARN" if st=="mixed" else "--")
        note = st
        if st == 'virgem': note = "virgem (%d ocorrencias)" % len(it["old"])
        elif st == 'patched': note = "JA PATCHED (%d ocorrencias)" % len(it["new"])
        elif st == 'mixed': note = "MISTO old=%d new=%d" % (len(it["old"]), len(it["new"]))
        elif st == 'absent': note = "ausente neste build"
        print("[%s] %-42s enc=%-9s old=%4dB pad=%2dB  %s" % (mark, r["id"][:42], r["enc"], r["old_len"], r["pad"], note))
    print("-- resumo%s: virgem=%d patched=%d mixed=%d ausente=%d total=%d" % ((" "+label) if label else "", counts["virgem"], counts["patched"], counts["mixed"], counts["absent"], len(results)))

def cmd_check(args):
    data = open(args.exe,'rb').read()
    rules, enc_map = load_all_rules()
    if not rules:
        print("ERRO: nenhum ruleset carregado."); return 2
    results, counts = scan(data, rules, enc_map)
    print("== CHECK AUTO (%d bytes) ==" % len(data))
    print("file: %s" % args.exe)
    print("rules carregadas: %d (de patch_opencode_264.py + patch_opencode.py, dedup)" % len(rules))
    print_scan(results, counts)
    present = counts["virgem"] + counts["patched"] + counts["mixed"]
    if present == 0:
        print("\nRESULT: NENHUMA REGRA RECONHECIDA. Build novo/desconhecido -> precisa gerar regras novas. (nada alterado)")
        return 2
    if counts["virgem"] == 0 and counts["mixed"] == 0:
        print("\nRESULT: JA PATCHED (todas as regras presentes estao patchadas).")
        return 0
    print("\nRESULT: PATCH APLICAVEL (%d regra(s) virgem/mista presentes). Ausentes=%d (podem nao existir neste build)." % (counts["virgem"]+counts["mixed"], counts["absent"]))
    return 0

def cmd_apply(args):
    src = os.path.abspath(args.exe)
    data = bytearray(open(src,'rb').read())
    size_before = len(data)
    sha_before = hashlib.sha256(data).hexdigest()
    rules, enc_map = load_all_rules()
    if not rules:
        print("ERRO: nenhum ruleset carregado."); return 2
    results, counts = scan(bytes(data), rules, enc_map)
    print("== APPLY AUTO ==")
    print("file: %s" % src)
    print("  tamanho=%d sha256=%s" % (size_before, sha_before))
    print("  rules carregadas: %d (uniao dedup)" % len(rules))
    print_scan(results, counts)
    present = counts["virgem"] + counts["patched"] + counts["mixed"]
    if present == 0:
        print("\nERRO: nenhuma regra reconhecida neste binario. Build novo/desconhecido -> precisa de regras novas. NADA ALTERADO.")
        return 2
    if counts["virgem"] == 0 and counts["mixed"] == 0:
        print("\nJA PATCHED. Nada a fazer.")
        # still write report if asked
        if args.report:
            rp = os.path.abspath(args.report)
            os.makedirs(os.path.dirname(rp), exist_ok=True)
            with open(rp, 'w', encoding='utf-8') as f:
                json.dump({"source":src,"output":src,"size":size_before,"sha256_before":sha_before,"sha256_after":sha_before,"status":"already-patched","counts":counts}, f, ensure_ascii=False, indent=2)
            print("Relatorio: %s" % rp)
        return 0

    # apply virgin + mixed
    report = []
    changed = 0
    for it in results:
        r = it["r"]; st = it["status"]
        if st == 'virgem' or st == 'mixed':
            offs = list(it["old"])  # patch all old occurrences
            for off in offs:
                data[off:off+r["old_len"]] = r["new_b"]
            report.append({"id": r["id"], "status": "patched", "offsets": [hex(x) for x in offs], "count": len(offs)})
            print("  patched  %-42s (%d ocorrencia(s))" % (r["id"][:42], len(offs)))
            changed += 1
        elif st == 'patched':
            report.append({"id": r["id"], "status": "already-patched", "count": len(it["new"])})
        else:
            report.append({"id": r["id"], "status": "absent"})

    if len(data) != size_before:
        raise AssertionError("tamanho mudou! %d -> %d" % (size_before, len(data)))

    out = os.path.abspath(args.output) if args.output else src
    if args.backup:
        bak = os.path.abspath(args.backup)
        if os.path.exists(bak):
            print("Backup ja existe: %s" % bak)
        elif out == src:
            os.makedirs(os.path.dirname(bak), exist_ok=True)
            shutil.copy2(src, bak)
            print("Backup criado: %s" % bak)
    elif out == src:
        print("AVISO: apply in-place sem --backup.")

    tmp = out + '.patching.%d.tmp' % os.getpid()
    with open(tmp, 'wb') as f: f.write(data)
    os.replace(tmp, out)
    sha_after = sha256_file(out)
    print("Gravado: %s" % out)
    print("  sha256_after=%s" % sha_after)

    if args.report:
        rp = os.path.abspath(args.report)
        os.makedirs(os.path.dirname(rp), exist_ok=True)
        with open(rp, 'w', encoding='utf-8') as f:
            json.dump({"source":src,"output":out,"size":size_before,"sha256_before":sha_before,"sha256_after":sha_after,"status":"patched","changed_rules":changed,"counts":counts,"rules":report}, f, ensure_ascii=False, indent=2)
        print("Relatorio: %s" % rp)
    print("APPLY OK (%d regra(s) aplicadas, %d ja patchadas, %d ausentes)." % (changed, counts["patched"], counts["absent"]))
    return 0

def main(argv=None):
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest='cmd', required=True)
    c = sub.add_parser('check'); c.add_argument('exe'); c.set_defaults(func=cmd_check)
    a = sub.add_parser('apply'); a.add_argument('exe'); a.add_argument('--output'); a.add_argument('--backup'); a.add_argument('--report'); a.set_defaults(func=cmd_apply)
    args = ap.parse_args(argv)
    try:
        return args.func(args)
    except Exception as e:
        print("ERRO: %s" % e, file=sys.stderr)
        return 2

if __name__ == '__main__':
    sys.exit(main())
