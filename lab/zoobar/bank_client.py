from debug import *
import rpclib

class TransferView(object):
    def __init__(self, d):
        self.id        = d['id']
        self.sender    = d['sender']
        self.recipient = d['recipient']
        self.amount    = d['amount']
        self.time      = d['time']

def create_account(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('create_account', username=username)

def transfer(sender, recipient, zoobars, token):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('transfer', sender=sender, recipient=recipient, zoobars=zoobars, token=token)

def balance(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('balance', username=username)

def get_log(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        rows = c.call('get_log', username=username)
    return [TransferView(r) for r in rows]