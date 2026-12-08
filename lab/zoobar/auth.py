from zoodb import *
from debug import *
import hashlib, random

def newtoken(db, cred):
    hashinput = "%s%.10f" % (cred.password, random.random())
    cred.token = hashlib.md5(hashinput).hexdigest()
    db.commit()
    return cred.token

import pbkdf2, os

def register(username, password):
    db = cred_setup()
    if db.query(Cred).get(username):
        return None
    salt = os.urandom(16)
    c = Cred()
    c.username = username
    c.salt     = salt.encode('hex')                          # 存 hex 字符串
    c.password = pbkdf2.PBKDF2(password, salt).hexread(32)   # 存 hex 散列
    db.add(c); db.commit()
    return newtoken(db, c)

def login(username, password):
    db = cred_setup()
    c = db.query(Cred).get(username)
    if not c:
        return None
    salt = c.salt.decode('hex')                              # 用注册时的盐
    h = pbkdf2.PBKDF2(password, salt).hexread(32)
    if h == c.password:
        return newtoken(db, c)
    return None

def check_token(username, token):
    db = cred_setup()
    cred = db.query(Cred).get(username)
    if cred and cred.token == token:
        return True
    return False