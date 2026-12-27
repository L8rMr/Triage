V = "1.1.18"
NAME = {"en-US": ("Triage: Control Your Mac & PC", "Remote Desktop & AI Alerts"), "es-MX": ("Triage: Control de Mac y PC", "Escritorio remoto y alertas IA")}
KEYWORDS = {"en-US": "monitor,system,screen,cpu,temp,ram,activity,task,manager,mouse,keyboard,widget,agent,windows,files"}   # es-MX keeps its own
PROMO = {"en-US": "Control your Mac or PC from your iPhone, approve your AI agent from anywhere, and quit what’s slowing your computer down. The full version is one payment, for good.",
         "es-MX": "El pulso de tu Mac o PC, en tu iPhone. Cierra lo que la frena, controla la pantalla y recibe un aviso de tu agente de IA. La versión completa es un solo pago."}
NEW = {"en-US": """• A NEW DESIGN: Home, Files, Remote, Tools, and Settings are redrawn. One sentence says how your computer is doing, and anything that needs you comes first.

• 15 THEMES: Each one now has its own layout. Save Point, Rig, Daybook, and Flip are new, and Triage Classic brings back the look you knew.

• A TRUER PULSE: The line beats at your computer’s own rate, drawn like a real heartbeat.

• AI QUESTIONS IN PLAIN WORDS: See what a command would do before you approve it.

• ALERTS AND UNDO: Look back at past alerts, and take back what Triage moved to the Trash.

• Fixes and polish across the app.""",
       "es-MX": """• NUEVO DISEÑO: Inicio, Archivos, Remoto, Herramientas y Ajustes están rediseñados. Una frase te dice cómo está tu computadora, y lo que te necesita va primero.

• 15 TEMAS: Cada uno tiene ahora su propio diseño. Save Point, Rig, Daybook y Flip son nuevos, y Triage Classic trae de vuelta el aspecto que ya conocías.

• UN PULSO MÁS FIEL: La línea late al ritmo de tu computadora, dibujada como un latido real.

• PREGUNTAS DE IA EN PALABRAS SENCILLAS: Mira qué haría un comando antes de aprobarlo.

• ALERTAS Y DESHACER: Revisa las alertas anteriores y recupera lo que Triage movió a la Papelera.

• Correcciones y mejoras en toda la app."""}
# small edits to the description that's already live, so nothing else in it changes
EDITS = {"en-US": [
    ("• Home Screen and Lock Screen widgets\n", "• Home Screen and Lock Screen widgets\n• 15 themes, each with its own layout\n"),
    ("TRIAGE PRO\n", "FULL VERSION\n"),
    ("Pro is a single purchase, not a subscription", "The full version is a single purchase, not a subscription"),
], "es-MX": [
    ("• Widgets para la pantalla de inicio y la pantalla bloqueada\n", "• Widgets para la pantalla de inicio y la pantalla bloqueada\n• 15 temas, cada uno con su propio diseño\n"),
    ("TRIAGE PRO\n", "VERSIÓN COMPLETA\n"),
    ("Pro es una sola compra, no una suscripción", "La versión completa es una sola compra, no una suscripción"),
]}
for l, (n, s) in NAME.items(): assert len(n) <= 30 and len(s) <= 30, (l, len(n), len(s))
for k in KEYWORDS.values(): assert len(k) <= 100, len(k)
for p in PROMO.values(): assert len(p) <= 170, len(p)
for w in NEW.values(): assert len(w) <= 4000, len(w)
