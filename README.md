# quiche-editor

A text editor for quiche eaters.[^1]

## Goals

Short-term - partial pico clone

 * General UI
 * open, save
 * cut/mark/uncut
 * find/replace (but case sensitive, unlike in pico)
 * insert from file
 * line overflow (no hard wrap, unlike in pico)
 * current cursor position
 * go to line begin, end, page up, page down
 * omit spell checker and other superfluous key commands
 * convert all line endings to unix (LF)

Short-term - improvements on pico

 * go to line/col
 * indent/dedent line/marked lines
 * indent on new line
 * go to line begin with/without indent
 * comment/uncomment line/marked lines

Medium-term

 * Syntax highlighting
 * Unicode
 * Multiple buffers
 * Mouse input
 * Single window, multiple launch points

[^1]: [Real Programmers Don't Use 
Pascal](https://www.pbm.com/~lindahl/real.programmers.html), letter to the 
editor of *Datamation*, vol 29 no 7, July 1983. See also Primagen 
(https://www.youtube.com/watch?v=_594mPXoHMI)
