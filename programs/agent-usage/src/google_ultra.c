#include "usage.h"
#include <limits.h>
#include <sqlite3.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int64_t nonneg(int64_t n) { return n > 0 ? n : 0; }

static int64_t add64(int64_t a, int64_t b) {
  if (b > 0 && a > INT64_MAX - b)
    return INT64_MAX;
  return a + b;
}

static void format_tokens(char *out, size_t size, int64_t n) {
  if (n < 0)
    n = 0;
  if (n >= 1000000000)
    snprintf(out, size, "%.2fB", (double)n / 1e9);
  else if (n >= 1000000)
    snprintf(out, size, "%.2fM", (double)n / 1e6);
  else if (n >= 1000)
    snprintf(out, size, "%.1fK", (double)n / 1e3);
  else
    snprintf(out, size, "%lld", (long long)n);
}

static void scan_opencode_db(Doc *d, Stats *stats, const char *db_path,
                             const char *provider, double now) {
  if (!db_path || !*db_path)
    return;
  sqlite3 *db = NULL;
  if (sqlite3_open_v2(db_path, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
    if (db)
      sqlite3_close(db);
    return;
  }
  sqlite3_busy_timeout(db, 2000);
  sqlite3_exec(db, "PRAGMA query_only = ON;", NULL, NULL, NULL);
  const char *sql =
      "SELECT m.session_id, m.time_created, json_extract(m.data, '$.model.id'),"
      " coalesce(json_extract(m.data, '$.tokens.input'), 0),"
      " coalesce(json_extract(m.data, '$.tokens.output'), 0),"
      " coalesce(json_extract(m.data, '$.tokens.reasoning'), 0),"
      " coalesce(json_extract(m.data, '$.tokens.cache.read'), 0),"
      " coalesce(json_extract(m.data, '$.tokens.cache.write'), 0)"
      " FROM session_message AS m"
      " LEFT JOIN session_v2 AS s ON s.id = m.session_id"
      " WHERE m.type = 'assistant'"
      " AND m.data LIKE ?1"
      " AND json_extract(m.data, '$.model.providerID') = ?2"
      " AND (s.fork_session_id IS NULL OR m.time_created >= s.time_created)";
  sqlite3_stmt *stmt = NULL;
  if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) == SQLITE_OK) {
    size_t plen = size_add(strlen(provider), 5);
    char *pattern = allocate(plen);
    snprintf(pattern, plen, "%%\"%s\"%%", provider);
    sqlite3_bind_text(stmt, 1, pattern, -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, provider, -1, SQLITE_STATIC);
    free(pattern);
    while (sqlite3_step(stmt) == SQLITE_ROW) {
      const char *sid = (const char *)sqlite3_column_text(stmt, 0);
      int64_t created = sqlite3_column_int64(stmt, 1);
      const char *model = (const char *)sqlite3_column_text(stmt, 2);
      int64_t tokens[4] = {
          nonneg(sqlite3_column_int64(stmt, 3)),
          add64(nonneg(sqlite3_column_int64(stmt, 4)),
                nonneg(sqlite3_column_int64(stmt, 5))),
          nonneg(sqlite3_column_int64(stmt, 6)),
          nonneg(sqlite3_column_int64(stmt, 7)),
      };
      char day[11];
      local_day(yyjson_mut_sint(d, created), now, day);
      const char *raw_sid = (sid && *sid) ? sid : "opencode";
      size_t slen = size_add(strlen(raw_sid), 10);
      char *session = allocate(slen);
      snprintf(session, slen, "opencode:%s", raw_sid);
      stats_add(stats, day, session, (model && *model) ? model : provider,
                tokens, 1);
      free(session);
    }
    sqlite3_finalize(stmt);
  }
  sqlite3_close(db);
}

static char *opencode_db_path(void) {
  const char *override = getenv("OPENCODE_DB");
  if (override && *override && strcmp(override, ":memory:"))
    return duplicate(override);
  const char *data = getenv("XDG_DATA_HOME");
  char *fallback = NULL;
  if (!data || !*data)
    data = fallback = join(home_dir(), ".local/share");
  char *path = join(data, "opencode/opencode.db");
  free(fallback);
  return path;
}

Val *google_ultra_record(Doc *d, Context *ctx, const char *db_path,
                         const char *pi_sessions) {
  double now = context_now(ctx);
  Stats *s = stats_new(now);
  scan_opencode_db(d, s, db_path, "google-ai-plan", now);
  stats_scan_pi(s, pi_sessions, "google-ai-plan", now);
  int64_t tokens_30d = stats_tokens_30d(s);
  int64_t prompts_30d = stats_prompts_30d(s);
  int64_t today_tokens = stats_today_tokens(s);
  int64_t total_prompts = stats_total_prompts(s);
  Val *stats = stats_finish(d, s);
  char note[160];
  if (tokens_30d > 0 && today_tokens > 0) {
    char month[32], today[32];
    format_tokens(month, sizeof month, tokens_30d);
    format_tokens(today, sizeof today, today_tokens);
    snprintf(note, sizeof note, "%s tokens (30d) · %s today · No quota meter",
             month, today);
  } else if (tokens_30d > 0) {
    char month[32];
    format_tokens(month, sizeof month, tokens_30d);
    snprintf(note, sizeof note, "%s tokens (30d) · %lld %s · No quota meter",
             month, (long long)prompts_30d,
             prompts_30d == 1 ? "turn" : "turns");
  } else if (total_prompts > 0) {
    snprintf(note, sizeof note, "%s", "0 tokens (30d) · No quota meter");
  } else {
    snprintf(note, sizeof note, "%s", "No quota meter · No local usage yet");
  }
  Allowance a = {
      .limits = yyjson_mut_arr(d),
      .tier = "Ultra",
      .status = "",
      .note = yyjson_mut_get_str(yyjson_mut_strcpy(d, note)),
  };
  Val *out = record(d, "google-ultra", "Google AI", stats, a, "", false, now);
  put(d, out, "showWhenUnavailable", yyjson_mut_bool(d, true));
  return out;
}

Val *collect_google_ultra(Doc *d, Context *ctx) {
  char *db_path = opencode_db_path();
  const char *raw = getenv("PI_AGENT_DIR");
  char *root = (raw && *raw) ? duplicate(raw) : join(home_dir(), ".pi/agent");
  char *sessions = join(root, "sessions");
  Val *out = google_ultra_record(d, ctx, db_path, sessions);
  free(sessions);
  free(root);
  free(db_path);
  return out;
}
