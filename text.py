V = "1.1.28"
NAME = {"en-US": ("Triage: Control Your Mac & PC", "Remote Desktop & AI Alerts"), "es-MX": ("Triage: Control de Mac y PC", "Escritorio remoto y alertas IA")}
KEYWORDS = {"en-US": "monitor,system,screen,cpu,temp,ram,activity,task,manager,mouse,keyboard,widget,agent,windows,files"}   # es-MX keeps its own
PROMO = {"en-US": "Control your Mac or PC from your iPhone, approve your AI agent from anywhere, and quit what’s slowing your computer down. The full version is one payment, for good.",
         "es-MX": "El pulso de tu Mac o PC, en tu iPhone. Cierra lo que la frena, controla la pantalla y recibe un aviso de tu agente de IA. La versión completa es un solo pago."}
NEW = {"en-US": """• TERMINAL: Your computer’s command line on your iPhone, with Docker logs, a shell in a container, and Compose. What you start keeps running after you leave. You turn it on at the computer, and it opens with Face ID or your passcode.

• EXPOSURE MAP: See what other devices, and the whole internet, can reach on your computer, what lets them in, and how to close it.

• YOUR STATS: What Triage has done for you, by day, week, month, and year.

• A GUIDE TO EVERYTHING: Every feature in one list. Find one, tap it, and you’re there. Take the quick tour, or see only what’s new.

• BETTER SIDEWAYS: Pages fit properly when you turn your iPhone.

• Fixes and polish across the app. Some of this needs the newest Triage on your computer.""",
       "es-MX": """• TERMINAL: La línea de comandos de tu computadora en tu iPhone, con registros de Docker, una terminal dentro de un contenedor y Compose. Lo que inicias sigue funcionando cuando te vas. Se activa en la computadora y se abre con Face ID o tu código.

• MAPA DE EXPOSICIÓN: Mira qué pueden alcanzar en tu computadora otros dispositivos y todo internet, qué los deja entrar y cómo cerrarlo.

• TUS ESTADÍSTICAS: Lo que Triage ha hecho por ti, por día, semana, mes y año.

• UNA GUÍA DE TODO: Todas las funciones en una sola lista. Busca una, tócala y listo. Haz el recorrido rápido o mira solo lo nuevo.

• MEJOR EN HORIZONTAL: Las páginas se acomodan bien cuando giras tu iPhone.

• Correcciones y mejoras en toda la app. Algunas funciones necesitan la versión más reciente de Triage en tu computadora."""}
# small edits to the description that's already live, so nothing else in it changes
EDITS = {"en-US": [("• Tools: edit PDFs, convert files, find duplicates, and more\n", "• Tools: edit PDFs, convert files, find duplicates, and more\n• Terminal: your computer’s command line, with Docker logs and Compose\n• Exposure Map: what other devices and the internet can reach on your computer, and how to close it\n")],
         "es-MX": [("• Liberar espacio: limpieza segura, todo va primero a la Papelera\n", "• Liberar espacio: limpieza segura, todo va primero a la Papelera\n• Terminal: la línea de comandos de tu computadora, con registros de Docker y Compose\n• Mapa de exposición: qué pueden alcanzar en tu computadora otros dispositivos e internet, y cómo cerrarlo\n")]}
for l, (n, s) in NAME.items(): assert len(n) <= 30 and len(s) <= 30, (l, len(n), len(s))
for k in KEYWORDS.values(): assert len(k) <= 100, len(k)
for p in PROMO.values(): assert len(p) <= 170, len(p)
for w in NEW.values(): assert len(w) <= 4000, len(w)
