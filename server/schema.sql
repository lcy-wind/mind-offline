CREATE TABLE IF NOT EXISTS guests (
 id text PRIMARY KEY, token_hash text UNIQUE NOT NULL, balance integer NOT NULL DEFAULT 300 CHECK(balance>=0),
 last_claim date, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS accounts (
 id text PRIMARY KEY REFERENCES guests(id), username text UNIQUE NOT NULL,
 password_hash text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS disabled boolean NOT NULL DEFAULT false;
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS admin_note text NOT NULL DEFAULT '';
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS last_login_at timestamptz;
CREATE TABLE IF NOT EXISTS customer_sessions (
 token_hash text PRIMARY KEY, account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 expires_at timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS customer_sessions_account ON customer_sessions(account_id);
CREATE TABLE IF NOT EXISTS music_bindings (
 account_id text PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
 music_uid text UNIQUE NOT NULL, nickname text NOT NULL, avatar text NOT NULL DEFAULT '',
 cookie_cipher bytea, bound_at timestamptz NOT NULL DEFAULT now(), expired boolean NOT NULL DEFAULT false
);
CREATE TABLE IF NOT EXISTS music_link_attempts (
 id text PRIMARY KEY, account_id text UNIQUE NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 session_hash text NOT NULL REFERENCES customer_sessions(token_hash) ON DELETE CASCADE,
 secret bytea NOT NULL, expires_at timestamptz NOT NULL
);
-- Independent provider tables preserve existing NetEase bindings and ciphertext unchanged.
CREATE TABLE IF NOT EXISTS kugou_music_bindings (
 account_id text PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
 music_uid text UNIQUE NOT NULL, nickname text NOT NULL, avatar text NOT NULL DEFAULT '',
 cookie_cipher bytea, bound_at timestamptz NOT NULL DEFAULT now(), expired boolean NOT NULL DEFAULT false
);
CREATE TABLE IF NOT EXISTS kugou_music_link_attempts (
 id text PRIMARY KEY, account_id text UNIQUE NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 session_hash text NOT NULL REFERENCES customer_sessions(token_hash) ON DELETE CASCADE,
 secret bytea NOT NULL, expires_at timestamptz NOT NULL
);
CREATE TABLE IF NOT EXISTS dishes (
 id serial PRIMARY KEY, name text NOT NULL, description text NOT NULL, category text NOT NULL,
 emoji text NOT NULL, price integer NOT NULL CHECK(price BETWEEN 1 AND 200), available boolean NOT NULL DEFAULT true
);
CREATE TABLE IF NOT EXISTS orders (
 id text PRIMARY KEY, number bigserial UNIQUE, guest_id text NOT NULL REFERENCES guests(id), request_key text NOT NULL,
 total integer NOT NULL CHECK(total>0), status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','cooking','ready','completed','cancelled')),
 mood text NOT NULL, note text NOT NULL DEFAULT '', quote text NOT NULL, items jsonb NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE(guest_id,request_key)
);
CREATE INDEX IF NOT EXISTS orders_guest_created ON orders(guest_id,created_at DESC);
-- The shared shop password and its legacy sessions are retired.
DROP TABLE IF EXISTS admin_sessions;
INSERT INTO dishes(id,name,description,category,emoji,price) VALUES
 (1,'周一去世拌面','把周一拌开，假装今天是周五。','续命主食','🍜',28),
 (2,'老板画的大饼','0 卡路里，100% 想象力。建议搭配现实食用。','续命主食','🫓',18),
 (3,'躺平蛋包饭','柔软地包住那个不想努力的你。','续命主食','🍳',32),
 (4,'内耗冰美式','一口清醒，两口怀疑人生。','精神饮品','☕',16),
 (5,'已读不回气泡水','消息先放着，气泡不会等你。','精神饮品','🧋',18),
 (6,'反卷柠檬茶','今天的酸，只来自柠檬。','精神饮品','🍋',22),
 (7,'摸鱼薯条','每一根都是带薪快乐。','摸鱼小食','🍟',15),
 (8,'情绪稳定布丁','晃一晃也没关系，你已经很棒了。','摸鱼小食','🍮',20),
 (9,'下班自由套餐','拌面 + 气泡水 + 不回工作消息的勇气。','离职套餐','🍱',48)
 ON CONFLICT(id) DO NOTHING;
SELECT setval(pg_get_serial_sequence('dishes','id'),GREATEST((SELECT COALESCE(max(id),1) FROM dishes),1));

-- Add the expanded menu once; generated IDs preserve dishes created by the shop owner.
CREATE TABLE IF NOT EXISTS schema_migrations (version text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now());
WITH applied AS (
 INSERT INTO schema_migrations(version) VALUES('20261010_expanded_menu_v1') ON CONFLICT DO NOTHING RETURNING version
)
INSERT INTO dishes(name,description,category,emoji,price)
SELECT name,description,category,emoji,price FROM (VALUES
 ('已读乱回炒饭','米饭粒粒分明，工作消息句句不回。','续命主食','🍚',26),
 ('带薪摸鱼酸菜鱼','鱼已经摸好了，酸菜负责替你阴阳怪气。','续命主食','🐟',38),
 ('拒绝加班咖喱饭','咖喱可以加，今天的班不能加。','续命主食','🍛',32),
 ('需求冻结牛肉面','牛肉加满，需求请下个版本再提。','续命主食','🥩',35),
 ('周五快乐汉堡','两片面包夹住五天的委屈，快乐大口吃。','续命主食','🍔',29),
 ('撤回消息奶茶','奶茶三分糖，刚才那句话当我没说。','精神饮品','🧋',19),
 ('开会静音拿铁','麦克风已关闭，咖啡因已上线。','精神饮品','☕',24),
 ('周报兑水柠檬水','工作内容适量展开，柠檬水不掺假。','精神饮品','🍋',12),
 ('情绪缓冲热可可','先缓冲一下，世界不差你这五分钟。','精神饮品','🍫',23),
 ('下班倒计时橙汁','维生素补上，今天的进度条快走完。','精神饮品','🍊',18),
 ('老板别叭叭鸡米花','嘴巴用来吃鸡米花，就没空听画饼。','摸鱼小食','🍗',22),
 ('周报压缩小蛋糕','把一周的辛苦，压缩成一口甜。','摸鱼小食','🍰',21),
 ('会议逃生甜甜圈','甜甜圈中间的洞，是通往下班的出口。','摸鱼小食','🍩',16),
 ('已完成烤肠','不用再改了，这根烤肠已经最终最终版。','摸鱼小食','🌭',14),
 ('周末预支冰淇淋','先尝一口周末，融化的只有烦恼。','摸鱼小食','🍨',18),
 ('周一重启套餐','咖喱饭 + 冰美式。重启大脑，不重启工作群。','离职套餐','🔋',45),
 ('带薪摸鱼双人餐','酸菜鱼 + 炒饭 + 两杯柠檬水，快乐找人平摊。','离职套餐','🐠',76),
 ('拒绝内耗快乐餐','汉堡 + 薯条 + 橙汁。今天只消耗卡路里。','离职套餐','🍟',52),
 ('工位隐身下午茶','拿铁 + 小蛋糕，暂时把在线状态设为离线。','离职套餐','🫖',39),
 ('精神离职毕业餐','牛肉面 + 热可可 + 甜甜圈，祝你准时下班。','离职套餐','🎓',66)
) AS additions(name,description,category,emoji,price)
WHERE EXISTS(SELECT 1 FROM applied);

-- Favorites belong only to Music Canteen and the signed-in food account.
CREATE TABLE IF NOT EXISTS canteen_music_favorites (
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 source text NOT NULL CHECK(source IN ('netease','joox','audius')),
 track_id text NOT NULL, track jsonb NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(account_id, source, track_id)
);

CREATE TABLE IF NOT EXISTS healing_conversations (
 id text PRIMARY KEY, account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 title text NOT NULL, mbti text NOT NULL, name text NOT NULL, style text NOT NULL DEFAULT '',
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS healing_conversations_owner ON healing_conversations(account_id,updated_at DESC);
CREATE TABLE IF NOT EXISTS healing_turns (
 conversation_id text NOT NULL REFERENCES healing_conversations(id) ON DELETE CASCADE,
 request_id text NOT NULL, user_content text NOT NULL, assistant_content text NOT NULL DEFAULT '',
 status text NOT NULL CHECK(status IN ('pending','complete','failed','interrupted')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(conversation_id,request_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS healing_one_pending ON healing_turns(conversation_id) WHERE status='pending';

-- Existing active orders resume from their current stage, with 30 seconds left.
ALTER TABLE orders ADD COLUMN IF NOT EXISTS auto_started_at timestamptz;
UPDATE orders SET auto_started_at=now()-CASE status
 WHEN 'cooking' THEN interval '30 seconds' WHEN 'ready' THEN interval '60 seconds'
 ELSE interval '0 seconds' END
WHERE auto_started_at IS NULL AND status IN ('pending','cooking','ready');
ALTER TABLE orders ALTER COLUMN auto_started_at SET DEFAULT now();
CREATE INDEX IF NOT EXISTS orders_automatic_active ON orders(auto_started_at)
 WHERE status IN ('pending','cooking','ready');

CREATE TABLE IF NOT EXISTS work_tasks (
 id text PRIMARY KEY,
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
 planned_at timestamptz,
 urgency integer NOT NULL DEFAULT 2 CHECK (urgency BETWEEN 1 AND 3),
 status text NOT NULL DEFAULT 'todo' CHECK (status IN ('todo','doing','done')),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS work_tasks_account ON work_tasks(account_id,created_at DESC);

ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_email text NOT NULL DEFAULT '';
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_at timestamptz;
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_state text NOT NULL DEFAULT 'off' CHECK (reminder_state IN ('off','pending','sending','sent','failed','cancelled','uncertain'));
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_sent_at timestamptz;
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_error text NOT NULL DEFAULT '';
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_attempts integer NOT NULL DEFAULT 0;
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_next_attempt timestamptz;
ALTER TABLE work_tasks ADD COLUMN IF NOT EXISTS reminder_claimed_at timestamptz;
CREATE INDEX IF NOT EXISTS work_reminders_due ON work_tasks(reminder_at) WHERE reminder_state='pending';

CREATE TABLE IF NOT EXISTS slim_profiles (
 account_id text PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
 gender text NOT NULL CHECK(gender IN ('male','female')),
 height double precision NOT NULL CHECK(height BETWEEN 100 AND 250)
);
CREATE TABLE IF NOT EXISTS slim_entries (
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 id text NOT NULL, day date NOT NULL, kind text NOT NULL CHECK(kind IN ('food','exercise','weight')),
 name text NOT NULL, quantity double precision NOT NULL, rate double precision NOT NULL,
 weight double precision NOT NULL, calories double precision NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(account_id,id)
);
CREATE INDEX IF NOT EXISTS slim_entries_owner_day ON slim_entries(account_id,day DESC,created_at DESC);

CREATE TABLE IF NOT EXISTS lobby_members (
 account_id text PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
 last_read bigint NOT NULL DEFAULT 0, muted_until timestamptz
);
CREATE TABLE IF NOT EXISTS lobby_messages (
 id bigserial PRIMARY KEY, account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 request_id text NOT NULL, content text NOT NULL,
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','retracted','removed')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(account_id,request_id)
);
CREATE INDEX IF NOT EXISTS lobby_messages_owner ON lobby_messages(account_id,created_at DESC);
CREATE TABLE IF NOT EXISTS lobby_reactions (
 message_id bigint NOT NULL REFERENCES lobby_messages(id) ON DELETE CASCADE,
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 emoji text NOT NULL CHECK(emoji IN ('🐟','😂','＋1','👍','❤️','🎉')),
 PRIMARY KEY(message_id,account_id,emoji)
);

ALTER TABLE accounts ADD COLUMN IF NOT EXISTS nickname text NOT NULL DEFAULT '';
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS mbti text NOT NULL DEFAULT '';
CREATE TABLE IF NOT EXISTS account_avatars (
 account_id text PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
 jpeg bytea NOT NULL CHECK(octet_length(jpeg)<=131072), version text NOT NULL
);

ALTER TABLE lobby_reactions DROP CONSTRAINT IF EXISTS lobby_reactions_emoji_check;
ALTER TABLE lobby_reactions ADD CONSTRAINT lobby_reactions_emoji_check CHECK(emoji IN ('🐟','😂','＋1','👍','❤️','🎉'));
-- Give legacy accounts a personal nickname without overwriting chosen names.
UPDATE accounts SET nickname=username WHERE nickname='';
ALTER TABLE accounts ADD COLUMN IF NOT EXISTS gender text NOT NULL DEFAULT '' CHECK(gender IN ('','male','female'));
CREATE TABLE IF NOT EXISTS lobby_message_reads (
 message_id bigint NOT NULL REFERENCES lobby_messages(id) ON DELETE CASCADE,
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 read_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(message_id,account_id)
);
CREATE TABLE IF NOT EXISTS bead_works (
 account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 id text NOT NULL, revision integer NOT NULL DEFAULT 1,
 data jsonb NOT NULL, updated_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(account_id,id)
);
CREATE INDEX IF NOT EXISTS bead_works_owner_updated ON bead_works(account_id,updated_at DESC,id);

ALTER TABLE lobby_messages ADD COLUMN IF NOT EXISTS bead_share jsonb;

CREATE TABLE IF NOT EXISTS gomoku_games (
 id text PRIMARY KEY, data jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS gomoku_table (id integer PRIMARY KEY CHECK(id=1),game_id text REFERENCES gomoku_games(id));
INSERT INTO gomoku_table(id) VALUES(1) ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS gomoku_bets (
 game_id text NOT NULL REFERENCES gomoku_games(id),account_id text NOT NULL REFERENCES accounts(id),
 lane text NOT NULL CHECK(lane IN ('player','audience')),side integer NOT NULL CHECK(side IN (1,2)),
 amount integer NOT NULL CHECK(amount BETWEEN 0 AND 100),payout integer NOT NULL DEFAULT 0 CHECK(payout>=0),settled boolean NOT NULL DEFAULT false,
 PRIMARY KEY(game_id,account_id)
);
CREATE TABLE IF NOT EXISTS gomoku_requests (
 account_id text NOT NULL REFERENCES accounts(id),request_id text NOT NULL,fingerprint text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(account_id,request_id)
);
CREATE TABLE IF NOT EXISTS gomoku_ledger (
 id bigserial PRIMARY KEY,game_id text NOT NULL REFERENCES gomoku_games(id),account_id text NOT NULL REFERENCES accounts(id),
 event_key text NOT NULL,lane text NOT NULL,delta integer NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(game_id,account_id,event_key)
);

-- Incremental logical chat-pool accounting. Large JSON snapshots are measured
-- as uncompressed UTF-8, so TOAST compression does not hide growth. Fixed row
-- allowances cover identifiers and per-record bookkeeping, not physical files.
CREATE TABLE IF NOT EXISTS lobby_pool (
 id integer PRIMARY KEY CHECK(id=1), used_bytes bigint NOT NULL DEFAULT 0 CHECK(used_bytes>=0),
 pruned_through bigint NOT NULL DEFAULT 0, pruned_messages bigint NOT NULL DEFAULT 0,
 last_cleanup_at timestamptz
);
CREATE OR REPLACE FUNCTION lobby_message_bytes(c text,b jsonb) RETURNS bigint
 LANGUAGE sql IMMUTABLE AS $$ SELECT 256::bigint+octet_length(c)+octet_length(COALESCE(b::text,'')) $$;
-- One-time baseline; subsequent startups do not rescan history.
INSERT INTO lobby_pool(id,used_bytes)
 SELECT 1,COALESCE((SELECT sum(lobby_message_bytes(content,bead_share)) FROM lobby_messages),0)
 +(SELECT count(*)*160 FROM lobby_message_reads)+(SELECT count(*)*192 FROM lobby_reactions)
 WHERE NOT EXISTS(SELECT 1 FROM lobby_pool WHERE id=1);
CREATE OR REPLACE FUNCTION lobby_pool_account() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE before_bytes bigint:=0;after_bytes bigint:=0;
BEGIN
 IF TG_TABLE_NAME='lobby_messages' THEN
  IF TG_OP<>'INSERT' THEN before_bytes:=lobby_message_bytes(OLD.content,OLD.bead_share); END IF;
  IF TG_OP<>'DELETE' THEN after_bytes:=lobby_message_bytes(NEW.content,NEW.bead_share); END IF;
 ELSE
  IF TG_OP<>'INSERT' THEN before_bytes:=CASE WHEN TG_TABLE_NAME='lobby_message_reads' THEN 160 ELSE 192 END; END IF;
  IF TG_OP<>'DELETE' THEN after_bytes:=CASE WHEN TG_TABLE_NAME='lobby_message_reads' THEN 160 ELSE 192 END; END IF;
 END IF;
 IF after_bytes<>before_bytes THEN UPDATE lobby_pool SET used_bytes=used_bytes+after_bytes-before_bytes WHERE id=1; END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS lobby_messages_pool_account ON lobby_messages;
CREATE TRIGGER lobby_messages_pool_account AFTER INSERT OR UPDATE OR DELETE ON lobby_messages FOR EACH ROW EXECUTE FUNCTION lobby_pool_account();
DROP TRIGGER IF EXISTS lobby_reads_pool_account ON lobby_message_reads;
CREATE TRIGGER lobby_reads_pool_account AFTER INSERT OR DELETE ON lobby_message_reads FOR EACH ROW EXECUTE FUNCTION lobby_pool_account();
DROP TRIGGER IF EXISTS lobby_reactions_pool_account ON lobby_reactions;
CREATE TRIGGER lobby_reactions_pool_account AFTER INSERT OR DELETE ON lobby_reactions FOR EACH ROW EXECUTE FUNCTION lobby_pool_account();
-- Recycle deleted chat pages earlier; do not run blocking VACUUM FULL online.
ALTER TABLE lobby_messages SET (autovacuum_vacuum_scale_factor=0.02,autovacuum_vacuum_threshold=1000);
ALTER TABLE lobby_message_reads SET (autovacuum_vacuum_scale_factor=0.02,autovacuum_vacuum_threshold=1000);
ALTER TABLE lobby_reactions SET (autovacuum_vacuum_scale_factor=0.02,autovacuum_vacuum_threshold=1000);

CREATE TABLE IF NOT EXISTS point_grants (
 campaign text NOT NULL, account_id text NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
 amount integer NOT NULL CHECK(amount>0), granted_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(campaign,account_id)
);

CREATE TABLE IF NOT EXISTS stage_books (
 id text PRIMARY KEY, title text NOT NULL, pages text[] NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
