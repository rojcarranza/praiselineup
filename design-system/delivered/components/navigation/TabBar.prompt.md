Floating glass capsule tab bar pinned 8px above the home indicator.
```jsx
<TabBar active="sunday" onChange={setTab} tabs={[
  {id:'sunday',label:'Home',icon:'house'},{id:'library',label:'Library',icon:'library-big'},
  {id:'tools',label:'Tools',icon:'metronome'},{id:'team',label:'Groups',icon:'users',badge:2}]} />
```
- Four tabs; Settings lives behind the avatar in each tab's nav bar.
