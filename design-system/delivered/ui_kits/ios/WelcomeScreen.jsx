(() => {
const { Button, TextField, Icon, ChoiceCard, Card, SegmentedControl } = window.PraiseEverywhereDesignSystem_881344;
const pageS = { height: '100%', overflow: 'auto', display: 'flex', flexDirection: 'column', padding: '64px 20px 40px', gap: 14, background: 'var(--bg-app)', boxSizing: 'border-box' };
const h1S = { margin: '4px 0 0', font: 'var(--type-display-l)', fontStretch: 'var(--display-stretch)', letterSpacing: 'var(--tracking-display)' };
const pS = { margin: 0, font: 'var(--type-callout)', color: 'var(--text-secondary)', textWrap: 'pretty' };
const apple = (label, onClick) => <button onClick={onClick} style={{ height: 54, borderRadius: 999, border: 0, background: '#000', color: '#fff', font: '600 17px/1 var(--font-sans)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}><Icon name="apple" size={18} />{label}</button>;
const age = <label style={{ display: 'flex', alignItems: 'center', gap: 10, font: 'var(--type-subhead)' }}><input type="checkbox" defaultChecked style={{ accentColor: 'var(--accent)', width: 22, height: 22 }} />I am 16 or older</label>;
function Back({ to }) { return <button onClick={to} style={{ alignSelf: 'flex-start', border: 0, background: 'none', color: 'var(--accent)', font: 'var(--type-body)', display: 'flex', alignItems: 'center', gap: 2, padding: 0, cursor: 'pointer' }}><Icon name="chevron-left" size={22} />Back</button>; }
function WelcomeScreen({ done, initial }) {
  const [step, setStep] = React.useState(initial || 'welcome');
  const [code, setCode] = React.useState('K7Q-4MD');
  const [part, setPart] = React.useState('Drums');
  const [joinState, setJoinState] = React.useState('ok');
  const finish = m => { window.PE.setMode && window.PE.setMode(m); done(); };
  if (step === 'choose') return (
    <div style={pageS}>
      <Back to={() => setStep('welcome')} />
      <h1 style={h1S}>How will you play?</h1>
      <p style={pS}>You can add a band or a church team later.</p>
      <ChoiceCard icon="user" title="Just me" subtitle="Your own songs, practice and stage mode. No account needed." onClick={() => finish('Just me')} />
      <ChoiceCard icon="music-2" title="With my band" subtitle="Shared songs, setlists, gigs and rehearsals." onClick={() => setStep('band-new')} />
      <ChoiceCard icon="church" title="With my church team" subtitle="Sunday setlists, the rota and the team feed." onClick={() => setStep('church-new')} />
      <ChoiceCard icon="ticket" title="Join with a code or link" subtitle="Your leader sent you an invite." onClick={() => setStep('join')} />
    </div>
  );
  if (step === 'band-new') return (
    <div style={pageS}>
      <Back to={() => setStep('choose')} />
      <h1 style={h1S}>Start your band</h1>
      <TextField label="Band name" value="The Wanderers" />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}><span style={{ font: 'var(--type-footnote)', fontWeight: 500, color: 'var(--text-secondary)' }}>Your part</span><SegmentedControl size="sm" options={['Guitar', 'Keys', 'Bass', 'Drums', 'Vocals']} value={part} onChange={setPart} /></div>
      {age}
      <p style={pS}>Your bandmates join free.</p>
      <div style={{ flex: 1 }} />
      {apple('Sign in with Apple and start', () => setStep('invite-band'))}
    </div>
  );
  if (step === 'church-new') return (
    <div style={pageS}>
      <Back to={() => setStep('choose')} />
      <h1 style={h1S}>Create a church</h1>
      <TextField label="Church name" value="Riverside Church" />
      <TextField label="Country" value="Netherlands" />
      <TextField label="CCLI licence (optional)" value="1234567" mono />
      <TextField label="First team" value="Sunday band" />
      {age}
      <div style={{ flex: 1 }} />
      {apple('Sign in with Apple and create', () => setStep('invite-church'))}
    </div>
  );
  if (step === 'invite-band' || step === 'invite-church') { const band = step === 'invite-band'; return (
    <div style={pageS}>
      <h1 style={{ ...h1S, marginTop: 40 }}>{band ? 'Invite your band' : 'Invite your team'}</h1>
      <p style={pS}>{band ? 'Send this to your bandmates. Joining is free.' : 'Send this to your worship team. Joining is free.'}</p>
      <Card padding={20} style={{ display: 'flex', flexDirection: 'column', gap: 8, alignItems: 'flex-start' }}>
        <span style={{ font: '500 34px/1 var(--font-mono)', letterSpacing: '.04em' }}>{band ? 'K7Q-4MD' : 'RVS-4K2'}</span>
        <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Valid for a week.</span>
        <Button variant="tinted" size="sm" icon="share">Share invite link</Button>
      </Card>
      <div style={{ flex: 1 }} />
      <Button size="lg" full onClick={() => finish(band ? 'Band' : 'Church')}>Done</Button>
    </div>
  ); }
  if (step === 'join') return (
    <div style={pageS}>
      <Back to={() => setStep('choose')} />
      <h1 style={h1S}>Join with a code</h1>
      <TextField label="Code" mono value={code} onChange={v => setCode(v.toUpperCase().slice(0, 7))} />
      <SegmentedControl size="sm" options={[{ value: 'ok', label: 'Valid' }, { value: 'expired', label: 'Expired' }, { value: 'member', label: 'Already in' }]} value={joinState} onChange={setJoinState} />
      {joinState === 'ok' && <Card padding={16} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
        <span style={{ font: 'var(--type-headline)' }}>The Wanderers · Band</span>
        <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Sam Mulder invited you</span>
        {age}
      </Card>}
      {joinState === 'expired' && <Card variant="tint" padding={16}><span style={{ font: 'var(--type-subhead)' }}>This invite has expired. Ask Sam for a new code.</span></Card>}
      {joinState === 'member' && <Card variant="tint" padding={16}><span style={{ font: 'var(--type-subhead)' }}>You're already in The Wanderers.</span></Card>}
      <div style={{ flex: 1 }} />
      {joinState === 'ok' ? apple('Sign in with Apple and join', () => finish('Band')) : <Button size="lg" full variant="secondary" onClick={() => setStep('choose')}>Back</Button>}
    </div>
  );
  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', padding: '112px 28px 36px', background: 'var(--green-950)', color: '#EEF1EA', boxSizing: 'border-box' }}>
      <img src="../../assets/logo-reversed.svg" alt="Play Skillfully" style={{ width: 210, alignSelf: 'flex-start', marginLeft: -4 }} />
      <h1 style={{ margin: '34px 0 0', font: '800 46px/1 var(--font-display)', fontStretch: '88%', letterSpacing: '-.025em', color: 'var(--sprout-400)' }}>Your songs, in your key, ready to play.</h1>
      <p style={{ margin: '16px 0 0', font: '500 17px/1.4 var(--font-sans)', color: '#C9D6CB' }}>Charts, a click and a stage view that works without Wi-Fi. For you, your band or your church team.</p>
      <div style={{ flex: 1 }} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
        <button onClick={() => setStep('choose')} style={{ height: 56, borderRadius: 999, border: 0, background: 'var(--sprout-400)', color: 'var(--green-950)', font: '700 17px/1 var(--font-sans)', cursor: 'pointer' }}>Get started</button>
        <button onClick={() => setStep('join')} style={{ height: 48, border: 0, background: 'none', color: 'var(--sprout-300)', font: '600 16px/1 var(--font-sans)', cursor: 'pointer' }}>I have an invite code</button>
      </div>
      <p style={{ margin: '10px 0 0', textAlign: 'center', font: 'italic 400 14px/1.3 var(--font-serif)', color: '#A3ADA5' }}>"Play skillfully, and shout for joy." Psalm 33:3</p>
    </div>
  );
}
window.WelcomeScreen = WelcomeScreen;
})();
