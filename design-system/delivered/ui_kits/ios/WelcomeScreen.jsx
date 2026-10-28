(() => {
const { Button, TextField, Icon } = window.PraiseEverywhereDesignSystem_881344;
function WelcomeScreen({ done }) {
  const [step, setStep] = React.useState('welcome');
  const [code, setCode] = React.useState('');
  if (step === 'join') return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', padding: '96px 24px 48px', gap: 20, background: 'var(--bg-app)' }}>
      <button onClick={() => setStep('welcome')} style={{ alignSelf: 'flex-start', border: 0, background: 'none', color: 'var(--accent)', font: 'var(--type-body)', display: 'flex', alignItems: 'center', gap: 2, padding: 0, cursor: 'pointer' }}><Icon name="chevron-left" size={22} />Back</button>
      <h1 style={{ margin: 0, font: 'var(--type-display-l)' }}>Join your team</h1>
      <p style={{ margin: 0, font: 'var(--type-callout)', color: 'var(--text-secondary)' }}>Enter the 6-character code your leader sent, or tap their invite link.</p>
      <TextField label="Invite code" mono value={code} onChange={v => setCode(v.toUpperCase().slice(0, 7))} placeholder="RVS-4K2" />
      {code.length >= 6 && <div style={{ background: 'var(--surface-card)', borderRadius: 16, padding: 14, display: 'flex', flexDirection: 'column', gap: 10, boxShadow: 'var(--shadow-xs)' }}>
        <span style={{ font: 'var(--type-headline)' }}>Riverside Church · Sunday band</span>
        <label style={{ display: 'flex', alignItems: 'center', gap: 10, font: 'var(--type-subhead)' }}><input type="checkbox" defaultChecked style={{ accentColor: 'var(--accent)', width: 20, height: 20 }} />I am 16 or older</label>
      </div>}
      <div style={{ flex: 1 }} />
      <Button size="lg" full disabled={code.length < 6} onClick={done}>Join</Button>
    </div>
  );
  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', padding: '120px 28px 48px', background: 'var(--green-800)', color: 'var(--linen-50)' }}>
      <img src="../../assets/logo-reversed.svg" alt="" style={{ width: 200, alignSelf: 'flex-start', marginLeft: -10 }} />
      <h1 style={{ margin: '28px 0 0', font: 'var(--type-display-xl)', letterSpacing: '-.02em' }}>Practise this Sunday's lineup, together.</h1>
      <p style={{ margin: '14px 0 0', font: 'var(--type-callout)', color: 'var(--green-200)' }}>Charts in your key, a click at the team's tempo, and a stage view that works without Wi-Fi.</p>
      <div style={{ flex: 1 }} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
        <button onClick={() => setStep('join')} style={{ height: 56, borderRadius: 999, border: 0, background: '#fff', color: '#000', font: '600 17px/1 var(--font-sans)', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, cursor: 'pointer' }}>Sign in with Apple</button>
        <button onClick={done} style={{ height: 48, border: 0, background: 'none', color: 'var(--sprout-300)', font: '600 16px/1 var(--font-sans)', cursor: 'pointer' }}>Create a church instead</button>
      </div>
    </div>
  );
}
window.WelcomeScreen = WelcomeScreen;
})();
