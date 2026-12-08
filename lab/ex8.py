#!/usr/bin/python
# test_ex8.py - manual verification for Exercise 8
# Run as root from ~/lab:  sudo python test_ex8.py
# Requires: alice and bob already registered via the web UI.

import sys
sys.path.insert(0, '/jail/zoobar')
import rpclib
import sqlite3

DB_CRED     = '/jail/zoobar/db/cred/cred.db'
DB_BANK     = '/jail/zoobar/db/bank/bank.db'
DB_TRANSFER = '/jail/zoobar/db/transfer/transfer.db'
SOCK        = '/jail/banksvc/sock'

def q(db, sql, args=()):
    conn = sqlite3.connect(db, timeout=5)
    cur = conn.cursor()
    cur.execute(sql, args)
    row = cur.fetchone()
    conn.close()
    return row

def get_token(u):
    r = q(DB_CRED, "select token from cred where username=?", (u,))
    return r[0] if r else None

def get_balance(u):
    r = q(DB_BANK, "select zoobars from bank where username=?", (u,))
    return r[0] if r else None

def get_transfer_count():
    r = q(DB_TRANSFER, "select count(*) from transfer")
    return r[0] if r else 0

def try_transfer(sender, recipient, amount, token, label):
    try:
        with rpclib.client_connect(SOCK) as c:
            c.call('transfer', sender=sender, recipient=recipient,
                   zoobars=amount, token=token)
        print "  %-40s ACCEPTED" % label
        return True
    except Exception:
        print "  %-40s REJECTED" % label
        return False

def main():
    alice_tok = get_token('alice')
    bob_tok   = get_token('bob')
    if not alice_tok or not bob_tok:
        print "ERROR: alice/bob not found in cred.db."
        print "Register them via the web UI first, then rerun."
        sys.exit(1)

    print "alice token: %s..." % alice_tok[:16]
    print "bob   token: %s..." % bob_tok[:16]
    print

    a0 = get_balance('alice')
    b0 = get_balance('bob')
    t0 = get_transfer_count()
    print "initial:  alice=%s  bob=%s  transfers=%s" % (a0, b0, t0)
    print

    print "== Negative tests (all must be REJECTED) =="
    try_transfer('alice', 'bob', 1, '',        'no token')
    try_transfer('alice', 'bob', 1, 'garbage', 'invalid token')
    try_transfer('alice', 'bob', 1, bob_tok,   "bob's token as sender=alice")
    print

    a1 = get_balance('alice')
    b1 = get_balance('bob')
    t1 = get_transfer_count()
    print "after neg: alice=%s  bob=%s  transfers=%s" % (a1, b1, t1)
    if (a1, b1, t1) == (a0, b0, t0):
        print "  OK: balances and transfer count unchanged"
    else:
        print "  FAIL: state changed after rejected requests!"
    print

    print "== Positive test (must be ACCEPTED) =="
    try_transfer('alice', 'bob', 1, alice_tok, "alice's own valid token")
    print

    a2 = get_balance('alice')
    b2 = get_balance('bob')
    t2 = get_transfer_count()
    print "after pos: alice=%s  bob=%s  transfers=%s" % (a2, b2, t2)
    if a2 == a1 - 1 and b2 == b1 + 1 and t2 == t1 + 1:
        print "  OK: balance -1/+1 and transfer record added"
    else:
        print "  FAIL: unexpected state after valid transfer"

if __name__ == '__main__':
    main()