import Rules.R33
import Rules.SongCases

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    IO.println (Songs.answer line.trimAscii.toString)
