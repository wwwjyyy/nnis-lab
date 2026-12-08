from debug import *
import rpclib

def create_account(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('create_account', username=username)

def transfer(sender, recipient, zoobars):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('transfer', sender=sender, recipient=recipient, zoobars=zoobars)

def balance(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('balance', username=username)

def get_log(username):
    with rpclib.client_connect('/banksvc/sock') as c:
        return c.call('get_log', username=username)