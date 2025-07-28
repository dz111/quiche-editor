# quiche-editor

A text editor for quiche eaters.[^1]

## Goals

Overarching requirements

 * Loads instantly
 * Handles files up to 1GB without undue stress
 * Interface is instantly intuitive and key commands readily displayed
 * Low learning curve counts over productivity of experienced user
 * Can be made available across variety of systems

Short-term - partial pico clone

 * General UI
 * open, save
 * cut/mark/uncut
 * find/replace (but case sensitive, unlike in pico)
 * insert from file
 * line overflow (no hard wrap, like nano unlike in pico)
 * current cursor position
 * go to line begin, end, page up, page down
 * omit spell checker and other superfluous key commands
 * convert all line endings to unix (LF)
 * suspended mode (not in pico, but in nano)

Short-term - improvements on pico

 * line numbers
 * go to line/col
 * indent/dedent line/marked lines
 * indent on new line
 * go to line begin with/without indent
 * comment/uncomment line/marked lines, replace/don't replace whitespace
 * rstrip lines

Medium-term

 * Syntax highlighting (treesitter)
 * Unicode
 * Multiple buffers
 * Mouse input
 * Single window, multiple launch points
 * multiple cursors
 * splits views (same file/different file)
 * undo history with graph
 * git integration
   * line diff status indicator in line number
   * diff view
   * commit


[^1]: [Real Programmers Don't Use 
Pascal](https://www.pbm.com/~lindahl/real.programmers.html), letter to the 
editor of *Datamation*, vol 29 no 7, July 1983. See also Primagen 
(https://www.youtube.com/watch?v=_594mPXoHMI)
