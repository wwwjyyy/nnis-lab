from zoodb import *
from debug import *
import time

def create_account(username):
    db = bank_setup()
    if db.query(Bank).get(username):
        return
    b = Bank()
    b.username = username
    db.add(b); db.commit()

def transfer(sender, recipient, zoobars, token=None):
    db = bank_setup()
    s = db.query(Bank).get(sender)
    r = db.query(Bank).get(recipient)
    if not s or not r:
        raise ValueError("no such account")
    if zoobars <= 0:
        raise ValueError("bad amount")
    if s.zoobars - zoobars < 0:
        raise ValueError("insufficient balance")
    s.zoobars -= zoobars
    r.zoobars += zoobars
    db.commit()

    tdb = transfer_setup()
    t = Transfer()
    t.sender = sender
    t.recipient = recipient
    t.amount = zoobars
    t.time = time.asctime()
    tdb.add(t); tdb.commit()

def balance(username):
    db = bank_setup()
    b = db.query(Bank).get(username)
    return b.zoobars if b else 0

def get_log(username):
    db = transfer_setup()
    return db.query(Transfer).filter(
        or_(Transfer.sender==username, Transfer.recipient==username)).all()