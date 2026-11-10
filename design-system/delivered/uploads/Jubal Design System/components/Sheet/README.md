Bottom sheet over the current screen; parent must be position:relative.
```jsx
<Sheet open={keyOpen} title="Key" onClose={() => setKeyOpen(false)}>
  <KeyPicker value="A" original="G" onChange={setKey} />
</Sheet>
```
- Slides up 360ms ease-out with a green-black scrim. Tap the scrim to close.
