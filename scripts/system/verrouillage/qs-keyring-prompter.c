/*
 * qs-keyring-prompter — remplace gcr-prompter (la fenêtre GTK « Déverrouiller le trousseau » de GNOME) :
 * il tient les mêmes noms D-Bus (org.gnome.keyring.SystemPrompter / PrivatePrompter), mais affiche la demande
 * dans l'île Quickshell (carte Material ou verre liquide selon le style).
 *
 * Secours (la demande par défaut de GNOME reprend la main dès que l'île ne répond plus) :
 *   1. l'île ne tourne pas, ou ne répond plus, quand ce programme démarre (c'est lui que D-Bus lance à la première
 *      demande) : la demande attend l'île (jusqu'à 60 s à l'ouverture de session, 3 s sinon) avant de passer au secours GNOME ;
 *   2. l'île plante PENDANT une demande : la demande en cours est annulée proprement, puis ce programme se transforme en
 *      gcr-prompter (le trousseau redemande, et c'est GNOME qui affiche la fenêtre) ;
 *   3. gcr-prompter introuvable : fenêtre zenity, en dernier recours.
 * Inactif, ce programme se ferme au bout de 15 s : la présence de l'île est donc revérifiée à chaque nouvelle demande.
 * QS_KEYRING_FORCE_GNOME=1 force le secours GNOME (essai).
 * Pour revenir à GNOME en permanence : retirer les deux fichiers de ~/.local/share/dbus-1/services.
 *
 * Échange avec l'île : $XDG_RUNTIME_DIR/qs-keyring/req-<id>.json (la demande), rep-<id> (la réponse :
 * « ok » ou « cancel », puis 0/1 pour la case à cocher, puis le mot de passe).
 * Compilation : gcc -O2 -o ~/.local/bin/qs-keyring-prompter qs-keyring-prompter.c $(pkg-config --cflags --libs gcr-4 gio-2.0)
 */
#define GCR_API_SUBJECT_TO_CHANGE
#include <gcr/gcr.h>
#include <gio/gio.h>
#include <string.h>
#include <unistd.h>
#include <glib/gstdio.h>

#define TYPE_QS_PROMPT (qs_prompt_get_type())
G_DECLARE_FINAL_TYPE(QsPrompt, qs_prompt, QS, PROMPT, GObject)

enum { PROP_0, PROP_TITLE, PROP_MESSAGE, PROP_DESCRIPTION, PROP_WARNING, PROP_PASSWORD_NEW, PROP_PASSWORD_STRENGTH,
       PROP_CHOICE_LABEL, PROP_CHOICE_CHOSEN, PROP_CALLER_WINDOW, PROP_CONTINUE_LABEL, PROP_CANCEL_LABEL };

struct _QsPrompt {
    GObject parent;
    gchar *title, *message, *description, *warning, *choice_label, *caller_window, *continue_label, *cancel_label;
    gboolean password_new, choice_chosen;
    /* demande en cours */
    GTask *task;
    gboolean confirm;
    guint poll_id;
    gint64 started;
    gchar *id, *rep_path, *req_path;
    gchar *password;
    GSubprocess *fallback;
    GCancellable *cancellable;
    gboolean using_fallback;
};

static void qs_prompt_iface_init(GcrPromptInterface *iface);
G_DEFINE_TYPE_WITH_CODE(QsPrompt, qs_prompt, G_TYPE_OBJECT, G_IMPLEMENT_INTERFACE(GCR_TYPE_PROMPT, qs_prompt_iface_init))

static GMainLoop *loop;
static guint idle_id;
static int busy_count;
static guint counter;

static const char *runtime_dir(void) { return g_get_user_runtime_dir(); }

static void arm_idle(void);
static gboolean idle_quit(gpointer d) { if (busy_count == 0) g_main_loop_quit(loop); return G_SOURCE_REMOVE; }
static void arm_idle(void) {
    if (idle_id) g_source_remove(idle_id);
    idle_id = busy_count == 0 ? g_timeout_add_seconds(15, idle_quit, NULL) : 0;
}

/* ---------- JSON minimal ---------- */
static void json_str(GString *s, const char *k, const char *v) {
    g_string_append_printf(s, "\"%s\":\"", k);
    for (const char *p = v ? v : ""; *p; p++) {
        switch (*p) {
        case '"': g_string_append(s, "\\\""); break;
        case '\\': g_string_append(s, "\\\\"); break;
        case '\n': g_string_append(s, "\\n"); break;
        case '\r': g_string_append(s, "\\r"); break;
        case '\t': g_string_append(s, "\\t"); break;
        default: if ((unsigned char)*p < 0x20) g_string_append_printf(s, "\\u%04x", *p); else g_string_append_c(s, *p);
        }
    }
    g_string_append(s, "\",");
}

/* Lancé par D-Bus tôt dans la session : WAYLAND_DISPLAY manque (le compositeur n'a pas encore publié son socket, ou D-Bus
 * n'a pas l'environnement graphique). Or `qs ipc`, gcr-prompter et zenity en ont besoin : on le déduit de
 * $XDG_RUNTIME_DIR/wayland-N, à chaque usage, tant qu'il n'est pas trouvé. */
static void ensure_display(void) {
    if (g_getenv("WAYLAND_DISPLAY")) return;
    GDir *d = g_dir_open(runtime_dir(), 0, NULL);
    const char *n;
    while (d && (n = g_dir_read_name(d)))
        if (g_str_has_prefix(n, "wayland-") && !g_str_has_suffix(n, ".lock")) { g_setenv("WAYLAND_DISPLAY", n, FALSE); break; }
    if (d) g_dir_close(d);
}

static void island_ipc(const char *fn, const char *arg, gboolean wait_ok, GSubprocess **out) {
    ensure_display();
    gchar *dir = g_build_filename(g_get_home_dir(), ".config/quickshell/dynamique-island", NULL);
    GError *err = NULL;
    GSubprocess *p = arg ? g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_SILENCE | G_SUBPROCESS_FLAGS_STDERR_SILENCE, &err, "qs", "-p", dir, "ipc", "call", "dynamique-island", fn, arg, NULL)
                         : g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_SILENCE | G_SUBPROCESS_FLAGS_STDERR_SILENCE, &err, "qs", "-p", dir, "ipc", "call", "dynamique-island", fn, NULL);
    g_free(dir);
    g_clear_error(&err);
    if (out) *out = p; else if (p) g_object_unref(p);
}

/* ---------- fin de demande ---------- */
static void finish_request(QsPrompt *self, gboolean ok, const char *pw, gboolean choice) {
    if (self->poll_id) { g_source_remove(self->poll_id); self->poll_id = 0; }
    if (self->rep_path) g_unlink(self->rep_path);
    if (self->req_path) g_unlink(self->req_path);
    g_free(self->password); self->password = NULL;
    if (ok && !self->confirm) self->password = g_strdup(pw ? pw : "");
    gcr_prompt_set_choice_chosen(GCR_PROMPT(self), choice);
    GTask *t = self->task; self->task = NULL;
    gboolean was_confirm = self->confirm;
    g_clear_pointer(&self->rep_path, g_free);
    g_clear_pointer(&self->req_path, g_free);
    g_clear_pointer(&self->id, g_free);
    g_clear_object(&self->fallback);
    self->using_fallback = FALSE;
    busy_count--;
    arm_idle();
    if (t) {
        if (was_confirm) g_task_return_int(t, ok ? GCR_PROMPT_REPLY_CONTINUE : GCR_PROMPT_REPLY_CANCEL);
        else g_task_return_pointer(t, ok ? self->password : NULL, NULL);
        g_object_unref(t);
    }
}

/* ---------- secours : zenity ---------- */
static void on_zenity_done(GObject *src, GAsyncResult *res, gpointer data) {
    QsPrompt *self = data;
    gchar *out = NULL;
    GError *err = NULL;
    gboolean ok = g_subprocess_communicate_utf8_finish(G_SUBPROCESS(src), res, &out, NULL, &err);
    g_clear_error(&err);
    if (!self->task) { g_free(out); g_object_unref(self); return; }
    gboolean good = ok && g_subprocess_get_if_exited(G_SUBPROCESS(src)) && g_subprocess_get_exit_status(G_SUBPROCESS(src)) == 0;
    gchar *pw = NULL;
    if (good && out && !self->confirm) {
        g_strchomp(out);
        if (self->password_new) {            /* « mot de passe|confirmation » */
            gchar **parts = g_strsplit(out, "|", 2);
            if (parts[0] && parts[1] && g_strcmp0(parts[0], parts[1]) == 0) pw = g_strdup(parts[0]); else good = FALSE;
            g_strfreev(parts);
        } else pw = g_strdup(out);
    }
    finish_request(self, good, pw, FALSE);
    g_free(pw); g_free(out);
    g_object_unref(self);
}

/* Se transforme en gcr-prompter (la demande de GNOME) ; ne revient que si le programme est absent. */
#define GNOME_PROMPTER "/usr/lib/gcr-prompter"
static gboolean hand_over_to_gnome(gpointer d) {
    ensure_display();
    if (g_file_test(GNOME_PROMPTER, G_FILE_TEST_IS_EXECUTABLE)) execl(GNOME_PROMPTER, "gcr-prompter", (char *)NULL);
    return G_SOURCE_REMOVE;
}

static void start_fallback(QsPrompt *self) {
    if (self->using_fallback || !self->task) return;
    self->using_fallback = TRUE;
    if (self->poll_id) { g_source_remove(self->poll_id); self->poll_id = 0; }
    island_ipc("keyringClose", NULL, FALSE, NULL);
    if (g_file_test(GNOME_PROMPTER, G_FILE_TEST_IS_EXECUTABLE)) {
        /* demande annulée proprement, puis GNOME reprend : le trousseau redemande et c'est sa fenêtre qui s'affiche */
        self->using_fallback = FALSE;
        finish_request(self, FALSE, NULL, FALSE);
        g_timeout_add(300, hand_over_to_gnome, NULL);
        return;
    }
    ensure_display();
    const char *title = self->title && *self->title ? self->title : "Trousseau";
    gchar *text = g_strdup_printf("%s%s%s", self->message ? self->message : "", self->description && *self->description ? "\n" : "", self->description ? self->description : "");
    GError *err = NULL;
    GSubprocess *p;
    if (self->confirm)
        p = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE, &err, "zenity", "--question", "--title", title, "--text", text, NULL);
    else if (self->password_new)
        p = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE, &err, "zenity", "--forms", "--title", title, "--text", text, "--add-password=Mot de passe", "--add-password=Confirmation", NULL);
    else
        p = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE, &err, "zenity", "--password", "--title", title, NULL);
    g_free(text);
    if (!p) { g_clear_error(&err); finish_request(self, FALSE, NULL, FALSE); return; }
    self->fallback = p;
    g_subprocess_communicate_utf8_async(p, NULL, NULL, on_zenity_done, g_object_ref(self));
}

/* ---------- attente de la réponse de l'île ---------- */
static gboolean island_running(void) {
    GDir *d = g_dir_open("/proc", 0, NULL);
    if (!d) return TRUE;
    const char *n; gboolean found = FALSE;
    while (!found && (n = g_dir_read_name(d))) {
        if (n[0] < '0' || n[0] > '9') continue;
        gchar *p = g_strdup_printf("/proc/%s/comm", n), *c = NULL;
        if (g_file_get_contents(p, &c, NULL, NULL)) { g_strchomp(c); if (!g_strcmp0(c, "quickshell")) found = TRUE; }
        g_free(p); g_free(c);
    }
    g_dir_close(d);
    return found;
}

static gboolean poll_reply(gpointer data) {
    QsPrompt *self = data;
    if (!self->task || self->using_fallback) { self->poll_id = 0; return G_SOURCE_REMOVE; }
    gchar *c = NULL;
    if (self->rep_path && g_file_get_contents(self->rep_path, &c, NULL, NULL)) {
        gchar **l = g_strsplit(c, "\n", 3);
        gboolean ok = l[0] && !g_strcmp0(l[0], "ok");
        gboolean choice = l[1] && !g_strcmp0(l[1], "1");
        self->poll_id = 0;
        finish_request(self, ok, l[0] && l[1] && l[2] ? l[2] : "", choice);
        g_strfreev(l);
        if (c) { memset(c, 0, strlen(c)); g_free(c); }
        return G_SOURCE_REMOVE;
    }
    /* l'île a disparu : secours */
    if (g_get_monotonic_time() - self->started > 2 * G_USEC_PER_SEC && !island_running()) { start_fallback(self); return G_SOURCE_REMOVE; }
    return G_SOURCE_CONTINUE;
}

/* Envoie la demande à l'île, puis attend la réponse ; échec immédiat (île absente) : secours. */
static gboolean island_ready(void);
static void send_to_island(QsPrompt *self) {
    GSubprocess *p = NULL;
    island_ipc("keyringPrompt", self->id, TRUE, &p);
    if (!p || !island_running()) { if (p) g_object_unref(p); start_fallback(self); return; }
    g_object_unref(p);
    self->poll_id = g_timeout_add(120, poll_reply, self);
}

/* L'île démarre encore (le trousseau réclame son mot de passe dès l'ouverture de session) : on l'attend.
 * 240 s à l'ouverture de session (le trousseau demande ~15 s après le démarrage, Hyprland et l'île arrivent ~1 min plus tard), 3 s sinon (île arrêtée ou plantée : GNOME reprend vite la main). */
static gboolean wait_island(gpointer data) {
    QsPrompt *self = data;
    if (!self->task || self->using_fallback) { self->poll_id = 0; return G_SOURCE_REMOVE; }
    if (island_ready()) { self->poll_id = 0; send_to_island(self); return G_SOURCE_REMOVE; }
    double up = 1e9; gchar *c = NULL;
    if (g_file_get_contents("/proc/uptime", &c, NULL, NULL)) { up = g_ascii_strtod(c, NULL); g_free(c); }
    gint64 limit = (up < 600 ? 240 : 3) * G_USEC_PER_SEC;
    if (g_getenv("QS_KEYRING_FORCE_GNOME") || g_get_monotonic_time() - self->started > limit) { self->poll_id = 0; start_fallback(self); return G_SOURCE_REMOVE; }
    return G_SOURCE_CONTINUE;
}

static void start_request(QsPrompt *self, gboolean confirm, GCancellable *cancellable, GAsyncReadyCallback cb, gpointer ud) {
    self->task = g_task_new(self, cancellable, cb, ud);
    self->confirm = confirm;
    busy_count++;
    arm_idle();
    self->started = g_get_monotonic_time();
    self->id = g_strdup_printf("%d-%u", (int)getpid(), ++counter);
    gchar *dir = g_build_filename(runtime_dir(), "qs-keyring", NULL);
    g_mkdir_with_parents(dir, 0700);
    self->req_path = g_strdup_printf("%s/req-%s.json", dir, self->id);
    self->rep_path = g_strdup_printf("%s/rep-%s", dir, self->id);
    g_free(dir);
    GString *j = g_string_new("{");
    json_str(j, "id", self->id);
    json_str(j, "kind", confirm ? "confirm" : "password");
    json_str(j, "title", self->title); json_str(j, "message", self->message);
    json_str(j, "description", self->description); json_str(j, "warning", self->warning);
    json_str(j, "choiceLabel", self->choice_label);
    json_str(j, "continueLabel", self->continue_label); json_str(j, "cancelLabel", self->cancel_label);
    g_string_append_printf(j, "\"passwordNew\":%s,\"choiceChosen\":%s}", self->password_new ? "true" : "false", self->choice_chosen ? "true" : "false");
    g_file_set_contents_full(self->req_path, j->str, j->len, G_FILE_SET_CONTENTS_NONE, 0600, NULL);
    g_string_free(j, TRUE);
    /* demande à l'île ; si elle n'est pas encore prête (ouverture de session), on l'attend avant de passer au secours */
    if (island_ready()) send_to_island(self);
    else self->poll_id = g_timeout_add(500, wait_island, self);
}

/* ---------- GcrPrompt ---------- */
static void prompt_password_async(GcrPrompt *prompt, GCancellable *c, GAsyncReadyCallback cb, gpointer ud) { start_request(QS_PROMPT(prompt), FALSE, c, cb, ud); }
static const gchar *prompt_password_finish(GcrPrompt *prompt, GAsyncResult *r, GError **e) { return g_task_propagate_pointer(G_TASK(r), e); }
static void prompt_confirm_async(GcrPrompt *prompt, GCancellable *c, GAsyncReadyCallback cb, gpointer ud) { start_request(QS_PROMPT(prompt), TRUE, c, cb, ud); }
static GcrPromptReply prompt_confirm_finish(GcrPrompt *prompt, GAsyncResult *r, GError **e) {
    GError *err = NULL; gssize v = g_task_propagate_int(G_TASK(r), &err);
    if (err) { g_propagate_error(e, err); return GCR_PROMPT_REPLY_CANCEL; }
    return (GcrPromptReply)v;
}
static void prompt_close(GcrPrompt *prompt) {
    QsPrompt *self = QS_PROMPT(prompt);
    if (self->task) { island_ipc("keyringClose", NULL, FALSE, NULL); if (self->fallback) g_subprocess_force_exit(self->fallback); else finish_request(self, FALSE, NULL, FALSE); }
}
static void qs_prompt_iface_init(GcrPromptInterface *iface) {
    iface->prompt_password_async = prompt_password_async;
    iface->prompt_password_finish = prompt_password_finish;
    iface->prompt_confirm_async = prompt_confirm_async;
    iface->prompt_confirm_finish = prompt_confirm_finish;
    iface->prompt_close = prompt_close;
}

static void set_str(gchar **dst, const GValue *v) { g_free(*dst); *dst = g_value_dup_string(v); }
static void qs_prompt_set_property(GObject *o, guint id, const GValue *v, GParamSpec *ps) {
    QsPrompt *s = QS_PROMPT(o);
    switch (id) {
    case PROP_TITLE: set_str(&s->title, v); break;
    case PROP_MESSAGE: set_str(&s->message, v); break;
    case PROP_DESCRIPTION: set_str(&s->description, v); break;
    case PROP_WARNING: set_str(&s->warning, v); break;
    case PROP_PASSWORD_NEW: s->password_new = g_value_get_boolean(v); break;
    case PROP_CHOICE_LABEL: set_str(&s->choice_label, v); break;
    case PROP_CHOICE_CHOSEN: s->choice_chosen = g_value_get_boolean(v); break;
    case PROP_CALLER_WINDOW: set_str(&s->caller_window, v); break;
    case PROP_CONTINUE_LABEL: set_str(&s->continue_label, v); break;
    case PROP_CANCEL_LABEL: set_str(&s->cancel_label, v); break;
    default: G_OBJECT_WARN_INVALID_PROPERTY_ID(o, id, ps);
    }
}
static void qs_prompt_get_property(GObject *o, guint id, GValue *v, GParamSpec *ps) {
    QsPrompt *s = QS_PROMPT(o);
    switch (id) {
    case PROP_TITLE: g_value_set_string(v, s->title ? s->title : ""); break;
    case PROP_MESSAGE: g_value_set_string(v, s->message ? s->message : ""); break;
    case PROP_DESCRIPTION: g_value_set_string(v, s->description ? s->description : ""); break;
    case PROP_WARNING: g_value_set_string(v, s->warning ? s->warning : ""); break;
    case PROP_PASSWORD_NEW: g_value_set_boolean(v, s->password_new); break;
    case PROP_PASSWORD_STRENGTH: g_value_set_int(v, 0); break;
    case PROP_CHOICE_LABEL: g_value_set_string(v, s->choice_label ? s->choice_label : ""); break;
    case PROP_CHOICE_CHOSEN: g_value_set_boolean(v, s->choice_chosen); break;
    case PROP_CALLER_WINDOW: g_value_set_string(v, s->caller_window ? s->caller_window : ""); break;
    case PROP_CONTINUE_LABEL: g_value_set_string(v, s->continue_label ? s->continue_label : ""); break;
    case PROP_CANCEL_LABEL: g_value_set_string(v, s->cancel_label ? s->cancel_label : ""); break;
    default: G_OBJECT_WARN_INVALID_PROPERTY_ID(o, id, ps);
    }
}
static void qs_prompt_finalize(GObject *o) {
    QsPrompt *s = QS_PROMPT(o);
    g_free(s->title); g_free(s->message); g_free(s->description); g_free(s->warning); g_free(s->choice_label);
    g_free(s->caller_window); g_free(s->continue_label); g_free(s->cancel_label); g_free(s->password);
    G_OBJECT_CLASS(qs_prompt_parent_class)->finalize(o);
}
static void qs_prompt_class_init(QsPromptClass *k) {
    GObjectClass *oc = G_OBJECT_CLASS(k);
    oc->set_property = qs_prompt_set_property; oc->get_property = qs_prompt_get_property; oc->finalize = qs_prompt_finalize;
    g_object_class_override_property(oc, PROP_TITLE, "title");
    g_object_class_override_property(oc, PROP_MESSAGE, "message");
    g_object_class_override_property(oc, PROP_DESCRIPTION, "description");
    g_object_class_override_property(oc, PROP_WARNING, "warning");
    g_object_class_override_property(oc, PROP_PASSWORD_NEW, "password-new");
    g_object_class_override_property(oc, PROP_PASSWORD_STRENGTH, "password-strength");
    g_object_class_override_property(oc, PROP_CHOICE_LABEL, "choice-label");
    g_object_class_override_property(oc, PROP_CHOICE_CHOSEN, "choice-chosen");
    g_object_class_override_property(oc, PROP_CALLER_WINDOW, "caller-window");
    g_object_class_override_property(oc, PROP_CONTINUE_LABEL, "continue-label");
    g_object_class_override_property(oc, PROP_CANCEL_LABEL, "cancel-label");
}
static void qs_prompt_init(QsPrompt *s) {}

/* ---------- D-Bus ---------- */
static GcrSystemPrompter *prompter;

static void on_name_lost(GDBusConnection *c, const gchar *name, gpointer d) { if (c == NULL || g_strcmp0(name, "org.gnome.keyring.SystemPrompter") == 0) g_main_loop_quit(loop); }

/* L'île tourne ET répond à ses commandes (qs ipc show, 2 s au plus) ? */
static gboolean island_ready(void) {
    if (g_getenv("QS_KEYRING_FORCE_GNOME")) return FALSE;
    if (!island_running()) return FALSE;
    ensure_display();
    gchar *dir = g_build_filename(g_get_home_dir(), ".config/quickshell/dynamique-island", NULL);
    gchar *argv[] = { "timeout", "2", "qs", "-p", dir, "ipc", "show", NULL };
    gint status = 1;
    gboolean ok = g_spawn_sync(NULL, argv, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL,
                               NULL, NULL, NULL, NULL, &status, NULL);
    g_free(dir);
    return ok && g_spawn_check_wait_status(status, NULL);
}

int main(void) {
    GError *err = NULL;
    if (g_getenv("QS_KEYRING_FORCE_GNOME")) hand_over_to_gnome(NULL);
    loop = g_main_loop_new(NULL, FALSE);
    GDBusConnection *conn = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &err);
    if (!conn) { g_printerr("bus : %s\n", err->message); return 1; }
    prompter = gcr_system_prompter_new(GCR_SYSTEM_PROMPTER_SINGLE, TYPE_QS_PROMPT);
    gcr_system_prompter_register(prompter, conn);
    g_bus_own_name_on_connection(conn, "org.gnome.keyring.SystemPrompter", G_BUS_NAME_OWNER_FLAGS_NONE, NULL, on_name_lost, NULL, NULL);
    g_bus_own_name_on_connection(conn, "org.gnome.keyring.PrivatePrompter", G_BUS_NAME_OWNER_FLAGS_NONE, NULL, NULL, NULL, NULL);
    arm_idle();
    g_main_loop_run(loop);
    gcr_system_prompter_unregister(prompter, TRUE);
    return 0;
}
