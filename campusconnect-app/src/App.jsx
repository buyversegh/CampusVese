import { useEffect, useState } from 'react'
import { BrowserRouter, NavLink, Navigate, Route, Routes, useNavigate, useParams } from 'react-router-dom'
import {
  ArrowLeft, Bell, Bookmark, ChevronRight, Compass, Flame,
  Home, Lock, LogOut, Mail, MapPin, MessageCircle, MoreHorizontal,
  Plus, Search, Send, Settings, ShieldCheck, Trash2, TrendingUp, User,
  Users, X, Check, AlertTriangle, Moon, Sun
} from 'lucide-react'

const seedPosts = [
  { id: 1, author: 'Hidden Squirrel', handle: '@hiddensquirrel', category: 'help', course: 'Computer Science', time: '15m ago', title: 'Lost my airpods near the library', body: 'If anyone found a pair of Gen 3 AirPods, please let me know. They have a blue case with a small dent.', likes: 38, comments: 8, votes: 0, anonymous: true, accent: 'from-emerald-500 to-teal-600', tags: ['lost', 'library'] },
  { id: 2, author: 'Campus Lion', handle: '@campuslion', category: 'events', course: 'Student Life', time: '32m ago', title: 'Free pizza at the CS lounge!', body: 'The club brought too many pizzas for the hackathon. Come grab a slice at Gates 2B.', likes: 126, comments: 21, votes: 0, anonymous: false, accent: 'from-orange-400 to-rose-500', tags: ['pizza', 'cs'] },
  { id: 3, author: 'Anonymous Owl', handle: '@anonymous', category: 'confessions', course: 'Freshman', time: '1h ago', title: 'Is the library cafe actually better than the dining hall?', body: 'I keep hearing different opinions. I need a serious coffee and study spot recommendation.', likes: 54, comments: 16, votes: 0, anonymous: true, accent: 'from-violet-500 to-fuchsia-500', tags: ['coffee', 'library'] },
  { id: 4, author: 'Engineering Owl', handle: '@engineeringowl', category: 'study', course: 'Mechanical Engineering', time: '2h ago', title: 'Algorithm midterm study group?', body: 'Planning a review session tomorrow evening. Anyone want to join or add questions?', likes: 72, comments: 12, votes: 0, anonymous: false, accent: 'from-blue-500 to-indigo-600', tags: ['study', 'algorithms'] },
]

function useStoredState(key, initialValue) {
  const [value, setValue] = useState(() => {
    try {
      const saved = localStorage.getItem(key)
      return saved ? JSON.parse(saved) : initialValue
    } catch {
      return initialValue
    }
  })
  useEffect(() => localStorage.setItem(key, JSON.stringify(value)), [key, value])
  return [value, setValue]
}

function Avatar({ name = 'Campus', size = 40, gradient = 'from-emerald-500 to-teal-600' }) {
  const initials = name.split(' ').map((part) => part[0]).join('').slice(0, 2).toUpperCase()
  return <div className={`avatar bg-gradient-to-br ${gradient}`} style={{ width: size, height: size }}>{initials}</div>
}

function AppShell() {
  const [posts, setPosts] = useStoredState('campus-posts', seedPosts)
  const [session, setSession] = useStoredState('campus-session', null)
  const [theme, setTheme] = useStoredState('campus-theme', 'dark')

  useEffect(() => {
    document.documentElement.classList.toggle('light', theme === 'light')
  }, [theme])

  if (!session) {
    return <Login onLogin={setSession} />
  }

  return (
    <div className="app-frame">
      <Routes>
        <Route path="/" element={<Feed posts={posts} setPosts={setPosts} />} />
        <Route path="/discover" element={<Discover posts={posts} />} />
        <Route path="/create" element={<CreatePost setPosts={setPosts} />} />
        <Route path="/post/:id" element={<PostDetail posts={posts} setPosts={setPosts} />} />
        <Route path="/messages" element={<Messages />} />
        <Route path="/notifications" element={<Notifications />} />
        <Route path="/profile" element={<Profile session={session} />} />
        <Route path="/settings" element={<SettingsPage session={session} setSession={setSession} theme={theme} setTheme={setTheme} />} />
        <Route path="/moderation" element={<Moderation />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
      <BottomNav />
    </div>
  )
}

function Login({ onLogin }) {
  const [mode, setMode] = useState('edu')
  const [value, setValue] = useState('')
  const [error, setError] = useState('')

  function submit(event) {
    event.preventDefault()
    const validEdu = /^[^\s@]+@[^\s@]+\.edu$/i.test(value.trim())
    const validPhone = value.replace(/\D/g, '').length >= 10
    const valid = mode === 'edu' ? validEdu : validPhone
    if (!valid) {
      setError(mode === 'edu' ? 'Enter a valid campus .edu email.' : 'Enter a valid 10-digit phone number.')
      return
    }
    onLogin({ name: 'Campus Ninja', handle: '@campus_ninja', value, method: mode })
  }

  return (
    <main className="auth-page">
      <div className="auth-card">
        <div className="brand-mark"><span>CC</span></div>
        <h1>Welcome back!</h1>
        <p className="muted">{mode === 'edu' ? 'Verify your campus .edu email to join the conversation.' : 'Enter your phone number to get started.'}</p>
        <div className="segmented">
          <button className={mode === 'edu' ? 'active' : ''} onClick={() => { setMode('edu'); setError('') }}><Mail size={16} /> Campus .edu</button>
          <button className={mode === 'phone' ? 'active' : ''} onClick={() => { setMode('phone'); setError('') }}><PhoneIcon /> Phone</button>
        </div>
        <form onSubmit={submit}>
          <label>{mode === 'edu' ? 'Campus Email' : 'Phone Number'}</label>
          <input type={mode === 'edu' ? 'email' : 'tel'} value={value} onChange={(event) => { setValue(event.target.value); setError('') }} placeholder={mode === 'edu' ? 'you@university.edu' : '(555) 000-0000'} />
          {error && <p className="error"><AlertTriangle size={15} /> {error}</p>}
          <button className="primary-button" type="submit">Continue <ChevronRight size={18} /></button>
        </form>
        <p className="legal">By continuing, you agree to the Terms of Service and Privacy Policy.</p>
      </div>
    </main>
  )
}

function PhoneIcon() {
  return <span className="phone-icon">#</span>
}

function TopBar({ title, back, action }) {
  const navigate = useNavigate()
  return (
    <header className="top-bar">
      {back ? <button className="icon-button" onClick={() => navigate(-1)} aria-label="Go back"><ArrowLeft size={20} /></button> : <div className="top-spacer" />}
      <h2>{title}</h2>
      <div className="top-action">{action}</div>
    </header>
  )
}

function Feed({ posts, setPosts }) {
  const [filter, setFilter] = useState('all')
  const visible = filter === 'all' ? posts : posts.filter((post) => post.category === filter)

  function vote(id, direction) {
    setPosts((current) => current.map((post) => post.id === id ? { ...post, votes: post.votes === direction ? 0 : direction, likes: post.likes + (post.votes === direction ? -direction : direction - post.votes) } : post))
  }

  return (
    <main className="page feed-page">
      <header className="feed-header">
        <div className="campus-title"><div className="brand-mini"><MapPin size={17} /></div><div><strong>Welcome to our platform</strong><small>Stanford · Live feed</small></div></div>
        <div className="header-actions">
          <NavLink to="/discover" className="icon-button" aria-label="Discover"><Search size={19} /></NavLink>
          <NavLink to="/messages" className="icon-button" aria-label="Messages"><Mail size={19} /></NavLink>
          <NavLink to="/notifications" className="icon-button alert" aria-label="Notifications"><Bell size={19} /></NavLink>
        </div>
      </header>
      <div className="filter-row">
        {[['all', 'Feed', Flame], ['confessions', 'Confession', Lock], ['events', 'Events', Users], ['study', 'Study', Bookmark], ['help', 'Help', AlertTriangle]].map(([key, label, Icon]) => (
          <button key={key} className={filter === key ? 'filter-chip active' : 'filter-chip'} onClick={() => setFilter(key)}><Icon size={15} /> {label}</button>
        ))}
      </div>
      <section className="feed-list">
        {visible.length ? visible.map((post) => (
          <article className="post-card" key={post.id}>
            <div className="post-meta">
              <div className="author-row"><Avatar name={post.author} gradient={post.accent} /><div><strong>{post.author}</strong><small>{post.course} · {post.time}</small></div></div>
              <button className="ghost-button" aria-label="More options"><MoreHorizontal size={18} /></button>
            </div>
            <NavLink to={`/post/${post.id}`} className="post-link">
              <h3>{post.title}</h3>
              <p>{post.body}</p>
            </NavLink>
            <div className="post-actions">
              <button className={post.votes === 1 ? 'active-vote' : ''} onClick={() => vote(post.id, 1)}><TrendingUp size={18} /> {post.likes}</button>
              <NavLink to={`/post/${post.id}`}><MessageCircle size={18} /> {post.comments}</NavLink>
              <button onClick={() => vote(post.id, -1)} className={post.votes === -1 ? 'active-vote down' : ''}>-</button>
            </div>
          </article>
        )) : <div className="empty-state"><Search size={32} /><h3>No posts found</h3><p>Try another category.</p></div>}
      </section>
      <NavLink to="/create" className="fab" aria-label="Create post"><Plus size={25} /></NavLink>
    </main>
  )
}

function CreatePost({ setPosts }) {
  const navigate = useNavigate()
  const [category, setCategory] = useState('confessions')
  const [title, setTitle] = useState('')
  const [body, setBody] = useState('')
  const [anonymous, setAnonymous] = useState(true)
  const [poll, setPoll] = useState(false)
  const [options, setOptions] = useState(['', ''])
  const placeholders = { confessions: "What's happening on campus?", study: 'Ask a question or share study notes...', events: 'Share what is happening...', help: 'Describe what you need...' }

  function publish(event) {
    event.preventDefault()
    if (!title.trim() && !body.trim()) return
    const post = { id: Date.now(), author: anonymous ? 'Anonymous Owl' : 'Campus Ninja', handle: anonymous ? '@anonymous' : '@campus_ninja', category, course: 'Campus Community', time: 'Just now', title: title.trim() || body.trim().slice(0, 55), body: body.trim() || title.trim(), likes: 0, comments: 0, votes: 0, anonymous, accent: 'from-emerald-500 to-teal-600', tags: [], poll: poll ? options.filter(Boolean) : null }
    setPosts((current) => [post, ...current])
    navigate(`/post/${post.id}`)
  }

  return (
    <main className="page">
      <TopBar title="New Post" back />
      <form className="composer" onSubmit={publish}>
        <div className="category-row">
          {['confessions', 'study', 'events', 'help'].map((item) => <button type="button" key={item} className={category === item ? 'category-chip active' : 'category-chip'} onClick={() => setCategory(item)}>{item}</button>)}
        </div>
        <input className="title-input" value={title} onChange={(event) => setTitle(event.target.value)} placeholder="Post title" />
        <textarea value={body} onChange={(event) => setBody(event.target.value)} maxLength={500} placeholder={placeholders[category]} />
        <div className="composer-meta"><span>{body.length}/500</span><button type="button" className={anonymous ? 'toggle active' : 'toggle'} onClick={() => setAnonymous((value) => !value)}><Lock size={14} /> Post as Anonymous</button></div>
        <button type="button" className={poll ? 'poll-button active' : 'poll-button'} onClick={() => setPoll((value) => !value)}>Add a poll</button>
        {poll && <div className="poll-editor">{options.map((option, index) => <div key={index}><input value={option} onChange={(event) => setOptions((current) => current.map((value, i) => i === index ? event.target.value : value))} placeholder={`Option ${index + 1}`} /><button type="button" onClick={() => setOptions((current) => current.filter((_, i) => i !== index))}><X size={15} /></button></div>)}{options.length < 4 && <button type="button" onClick={() => setOptions((current) => [...current, ''])}>+ Add option</button>}</div>}
        <button className="primary-button publish-button" type="submit">Publish Post</button>
      </form>
    </main>
  )
}

function PostDetail({ posts, setPosts }) {
  const { id } = useParams()
  const post = posts.find((item) => String(item.id) === id)
  const [comments, setComments] = useStoredState(`campus-comments-${id}`, [])
  const [text, setText] = useState('')
  const [selectedPoll, setSelectedPoll] = useState(null)
  const [following, setFollowing] = useState(false)
  if (!post) return <Navigate to="/" replace />

  function addComment(event) {
    event.preventDefault()
    if (!text.trim()) return
    setComments((current) => [...current, { id: Date.now(), author: 'Campus Ninja', text: text.trim(), time: 'Now' }])
    setPosts((current) => current.map((item) => item.id === post.id ? { ...item, comments: item.comments + 1 } : item))
    setText('')
  }

  return (
    <main className="page detail-page">
      <TopBar title="Post" back />
      <article className="detail-card">
        <div className="post-meta">
          <div className="author-row"><Avatar name={post.author} gradient={post.accent} /><div><strong>{post.author}</strong><small>{post.course} · {post.time}</small></div></div>
          <button className={following ? 'follow-button following' : 'follow-button'} onClick={() => setFollowing((value) => !value)}>{following ? 'Following' : 'Follow'}</button>
        </div>
        <h1>{post.title}</h1><p>{post.body}</p>
        {post.poll && <div className="poll-options">{post.poll.map((option, index) => { const percent = selectedPoll === null ? (index === 0 ? 62 : 38) : selectedPoll === index ? 71 : 29; return <button key={option} className={selectedPoll === index ? 'poll-option selected' : 'poll-option'} onClick={() => setSelectedPoll(index)}><span>{option}</span><strong>{selectedPoll !== null ? `${percent}%` : ''}</strong></button> })}</div>}
      </article>
      <section className="comments-section">
        <h3>Comments ({post.comments + comments.length})</h3>
        {comments.map((comment) => <div className="comment" key={comment.id}><Avatar name={comment.author} size={34} /><div><strong>{comment.author}</strong><small>{comment.time}</small><p>{comment.text}</p></div></div>)}
        {comments.length === 0 && <p className="muted">Be the first to add a comment.</p>}
      </section>
      <form className="comment-form" onSubmit={addComment}><Avatar name="Campus Ninja" size={36} /><input value={text} onChange={(event) => setText(event.target.value)} placeholder="Write a comment..." /><button type="submit" aria-label="Send comment"><Send size={18} /></button></form>
    </main>
  )
}

function Discover({ posts }) {
  const [query, setQuery] = useState('')
  const [topic, setTopic] = useState('')
  const topics = ['ExamSeason', 'CampusCoffee', 'Hackathon2024', 'FreshersWeek', 'StudyMode', 'ArtsNight']
  const filtered = posts.filter((post) => `${post.title} ${post.body} ${post.tags.join(' ')}`.toLowerCase().includes(query.toLowerCase()) && (!topic || `${post.title} ${post.tags.join(' ')}`.toLowerCase().includes(topic.toLower())
  ))
  return (
    <main className="page discover-page">
      <TopBar title="Search and Discover" />
      <div className="search-box"><Search size={18} /><input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Campus, clubs, or topics..." />{query && <button onClick={() => setQuery('')}><X size={16} /></button>}</div>
      <section><div className="section-heading"><h3>Trending Topics</h3></div><div className="topic-row">{topics.map((item) => <button key={item} className={topic === item.toLowerCase() ? 'topic-chip active' : 'topic-chip'} onClick={() => setTopic(topic === item.toLowerCase() ? '' : item.toLower())}>#{item}</button>)}</div></section>
      <section><div className="section-heading"><h3>Popular Near You</h3><small><MapPin size={13} /> Main Campus</small></div><div className="discover-cards">{filtered.map((post) => <article className="discover-card" key={post.id}><div className="author-row"><Avatar name={post.author} size={34} gradient={post.accent} /><div><strong>{post.author}</strong><small>Nearby · {post.time}</small></div></div><p>{post.title}</p><div className="card-stats"><span><Flame size={15} /> {post.likes}</span><span><MessageCircle size={15} /> {post.comments}</span></div></article>)}</div>{filtered.length === 0 && <div className="empty-state"><Search size={30} /><h3>No campus matches found</h3><button onClick={() => { setQuery(''); setTopic('') }}>Clear filters</button></div>}</section>
    </main>
  )
}

function Messages() {
  const [selected, setSelected] = useState(null)
  const [query, setQuery] = useState('')
  const [draft, setDraft] = useState('')
  const [threads, setThreads] = useStoredState('campus-threads', [
    { id: 1, name: 'Quantum Squirrel', preview: 'Can you send me the notes?', unread: 2, messages: [{ from: 'them', text: 'Can you send me the notes?', time: '10:24 AM' }] },
    { id: 2, name: 'Library Lion', preview: 'I found the blue case!', unread: 0, messages: [{ from: 'them', text: 'I found the blue case!', time: 'Yesterday' }] },
  ])
  const visible = threads.filter((thread) => thread.name.toLowerCase().includes(query.toLower())
  )
  function open(thread) {
    setSelected(thread.id)
    setThreads((current) => current.map((item) => item.id === thread.id ? { ...item, unread: 0 } : item))
  }
  function send(event) {
    event.preventDefault()
    if (!draft.trim() || !selected) return
    setThreads((current) => current.map((thread) => thread.id === selected ? { ...thread, preview: `You: ${draft.trim()}`, messages: [...thread.messages, { from: 'me', text: draft.trim(), time: 'Now' }] } : thread))
    setDraft('')
  }
  const active = threads.find((thread) => thread.id === selected)
  return (
    <main className="page messages-page">
      <TopBar title="Messages" />
      {active ? <><div className="chat-header"><button onClick={() => setSelected(null)}><ArrowLeft size={18} /></button><Avatar name={active.name} size={38} /><strong>{active.name}</strong></div><div className="chat-thread">{active.messages.map((message, index) => <div key={index} className={message.from === 'me' ? 'bubble me' : 'bubble'}><p>{message.text}</p><small>{message.time}</small></div>)}</div><form className="chat-form" onSubmit={send}><input value={draft} onChange={(event) => setDraft(event.target.value)} placeholder="Message..." /><button type="submit"><Send size={17} /></button></form></> : <><div className="privacy-hint"><Lock size={16} /> Your identity is hidden behind your campus nickname.</div><div className="search-box"><Search size={18} /><input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search nicknames or messages" /></div><div className="thread-list">{visible.map((thread) => <button className="thread-row" key={thread.id} onClick={() => open(thread)}><Avatar name={thread.name} size={48} /><div><strong>{thread.name}</strong><p>{thread.preview}</p></div>{thread.unread > 0 && <span className="unread-count">{thread.unread}</span>}</button>)}</div></>}
    </main>
  )
}

function Notifications() {
  const [filter, setFilter] = useState('all')
  const [items, setItems] = useStoredState('campus-notifications', [
    { id: 1, type: 'alerts', unread: true, title: 'Campus Alert: Event at the Quad', text: 'Free pizza and music until 4 PM.', time: '2m' },
    { id: 2, type: 'trending', unread: true, title: 'Your post is trending!', text: '500+ students are viewing your post.', time: '18m' },
    { id: 3, type: 'replies', unread: true, title: 'Quantum Squirrel replied', text: 'That sounds like a great study spot.', time: '45m' },
    { id: 4, type: 'replies', unread: false, title: 'New comment on your post', text: 'Campus Lion: Count me in!', time: '1h' },
  ])
  const visible = filter === 'all' ? items : filter === 'unread' ? items.filter((item) => item.unread) : items.filter((item) => item.type === filter)
  function markRead(id) { setItems((current) => current.map((item) => item.id === id ? { ...item, unread: false } : item)) }
  return (
    <main className="page">
      <TopBar title="Notifications" action={<button className="icon-button" onClick={() => setItems((current) => current.map((item) => ({ ...item, unread: false })))}><Check size={19} /></button>} />
      <div className="filter-row notification-filters">{['all', 'unread', 'replies', 'alerts', 'trending'].map((item) => <button key={item} className={filter === item ? 'filter-chip active' : 'filter-chip'} onClick={() => setFilter(item)}>{item}</button>)}</div>
      <section className="notification-list">{visible.map((item) => <button className="notification-row" key={item.id} onClick={() => markRead(item.id)}><div className="notification-icon">{item.type === 'alerts' ? <AlertTriangle size={19} /> : item.type === 'trending' ? <TrendingUp size={19} /> : <MessageCircle size={19} />}</div><div><strong>{item.title}</strong><p>{item.text}</p></div><div className="notification-time">{item.time}{item.unread && <span className="unread-dot" />}</div></button>)}</section>
    </main>
  )
}

function Profile({ session }) {
  const [tab, setTab] = useState('posts')
  return (
    <main className="page profile-page">
      <TopBar title="Profile" action={<NavLink to="/settings" className="icon-button"><Settings size={19} /></NavLink>} />
      <section className="profile-header"><div className="profile-avatar"><Avatar name={session.name} size={92} gradient="from-emerald-500 to-violet-500" /></div><h1>{session.name}</h1><p>{session.handle}</p><span>Joined September 2023</span><NavLink to="/settings" className="profile-edit">Edit Profile</NavLink></section>
      <div className="profile-tabs"><button className={tab === 'posts' ? 'active' : ''} onClick={() => setTab('posts')}>My Posts</button><button className={tab === 'replies' ? 'active' : ''} onClick={() => setTab('replies')}>Replies</button></div>
      <section className="profile-content"><div className="empty-state"><MessageCircle size={30} /><h3>{tab === 'posts' ? 'No posts yet' : 'No replies yet'}</h3><p>{tab === 'posts' ? 'Share the first update with campus.' : 'Join a conversation to get started.'}</p></div></section>
    </main>
  )
}

function SettingsPage({ session, setSession, theme, setTheme }) {
  const [push, setPush] = useStoredState('campus-push', true)
  const [nickname, setNickname] = useState(session.handle.replace('@', ''))
  const [bio, setBio] = useState('Student. Builder. Campus explorer.')

  function save() { setSession({ ...session, handle: `@${nickname}` }); localStorage.setItem('campus-profile-nickname', nickname) }
  return (
    <main className="page">
      <TopBar title="Profile Settings" back action={<button className="text-button" onClick={save}>Save</button>} />
      <section className="settings-card"><label>Nickname<input value={nickname} onChange={(event) => setNickname(event.target.value)} /></label><label>Bio<textarea value={bio} onChange={(event) => setBio(event.target.value)} /></label></section>
      <section className="settings-card"><div className="setting-row"><div><strong>Push Notifications</strong><p>Replies, alerts, and updates</p></div><button className={push ? 'switch active' : 'switch'} onClick={() => setPush((value) => !value)}><span /></button></div><div className="setting-row"><div><strong>{theme === 'dark' ? 'Dark Mode' : 'Light Mode'}</strong><p>Change app appearance</p></div><button className="theme-button" onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}>{theme === 'dark' ? <Moon size={18} /> : <Sun size={18} />}</button></div></section>
      <section className="settings-actions"><button onClick={() => setSession(null)}><LogOut size={17} /> Log Out</button><button className="danger" onClick={() => { localStorage.clear(); setSession(null) }}><Trash2 size={17} /> Delete Account</button></section>
    </main>
  )
}

function Moderation() {
  const [filter, setFilter] = useState('all')
  const [reports, setReports] = useStoredState('campus-reports', [
    { id: 1, category: 'harassment', status: 'pending', text: 'This person is always late to the study group and it is annoying everyone.', reportCount: 3 },
    { id: 2, category: 'spam', status: 'pending', text: 'Repeated promotional message for an off-campus promotion.', reportCount: 5 },
    { id: 3, category: 'hate_speech', status: 'pending', text: 'A targeted insult in the comments section.', reportCount: 2 },
  ])
  const visible = filter === 'all' ? reports : reports.filter((report) => report.category === filter)
  function resolve(id, status) { setReports((current) => current.map((report) => report.id === id ? { ...report, status } : report)) }
  return (
    <main className="page">
      <TopBar title="Moderation Queue" back />
      <div className="filter-row">{['all', 'spam', 'harassment', 'hate_speech'].map((item) => <button key={item} className={filter === item ? 'filter-chip active' : 'filter-chip'} onClick={() => setFilter(item)}>{item.replace('_', ' ')}</button>)}</div>
      <section className="report-list">{visible.map((report) => <article className="report-card" key={report.id}><div className="report-label"><ShieldCheck size={16} /> Reported for {report.category.replace('_', ' ')}</div><p>“{report.text}”</p><span>{report.reportCount} reports</span>{report.status === 'pending' ? <div className="report-actions"><button onClick={() => resolve(report.id, 'kept')}>Keep</button><button className="remove" onClick={() => resolve(report.id, 'removed')}>Remove</button></div> : <div className="resolved">{report.status === 'removed' ? 'Post removed' : 'Report dismissed'} <button onClick={() => resolve(report.id, 'pending')}>Undo</button></div>}</article>)}</section>
    </main>
  )
}

function BottomNav() {
  return (
    <nav className="bottom-nav" aria-label="Primary navigation">
      <NavLink to="/" end><Home size={20} /><span>Feed</span></NavLink>
      <NavLink to="/discover"><Compass size={20} /><span>Discover</span></NavLink>
      <NavLink to="/messages"><MessageCircle size={20} /><span>Chats</span></NavLink>
      <NavLink to="/notifications"><Bell size={20} /><span>Alerts</span></NavLink>
      <NavLink to="/profile"><User size={20} /><span>Profile</span></NavLink>
    </nav>
  )
}

export default function App() {
  return <BrowserRouter><AppShell /></BrowserRouter>
}
