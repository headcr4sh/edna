// Community naming rules and syllables from Andy Martin's EDTS (BSD 3-Clause).
// https://bitbucket.org/Esvandiary/edts/src/5d65cb65a53c/edtslib/pgdata.py
// See assets/licenses/EDTS-BSD-3-Clause.txt for the copyright notice and licence.

/// The procedural name of a 1,280 ly sector, before any named-region overrides.
/// Indices start at (-49985, -40985, -24105). Unrepresentable indices outside
/// the galaxy have no name.
String sectorName(final int x, final int y, final int z) {
  if (x < 0 || x >= 128 || y < 0 || y >= 64 || z < 0 || z >= 128) return '';
  // The naming grid reserves seven bits even for the shorter Y axis.
  final index = x | y << 7 | z << 14;
  if (_twoWords(index)) {
    return '${_word(_evenBits(index))} ${_word(_evenBits(index >> 1))}';
  }

  final (start, offset) = _starts[index];
  // A single word alternates vowels and consonants. When a middle
  // syllable runs out of endings, its offset selects a second middle.
  final consonantFirst = 'AEIOU'.contains(start[0]);
  final (middle, next) = (consonantFirst ? _consonants : _vowels)[offset];
  final endings = consonantFirst ? _vowelEnds : _consonantEnds;
  if (next < endings.length) return '$start$middle${endings[next]}';

  final (extra, last) = (consonantFirst ? _vowels : _consonants)[next];
  final remaining = consonantFirst ? _consonantEnds : _vowelEnds;
  if (last >= remaining.length) return '';
  return '$start$middle$extra${remaining[last]}';
}

// The low bit of the Jenkins 32-bit integer hash picks the naming scheme.
bool _twoWords(int index) {
  index = (index + (index << 12)) & 0xffffffff;
  index ^= index >> 22;
  index = (index + (index << 4)) & 0xffffffff;
  index ^= index >> 9;
  index = (index + (index << 10)) & 0xffffffff;
  index ^= index >> 2;
  index = (index + (index << 7)) & 0xffffffff;
  return (index ^ (index >> 12)).isOdd;
}

// In two-word names, alternate bits of the sector index encode each word.
int _evenBits(int n) {
  n &= 0x555555;
  n = (n | n >> 1) & 0x333333;
  n = (n | n >> 2) & 0x0f0f0f;
  n = (n | n >> 4) & 0x00ff00ff;
  return (n | n >> 8) & 0xffff;
}

String _word(final int index) {
  final (start, offset) = _starts[index];
  const consonantEnd = {
    'Eo',
    'Oo',
    'Eu',
    'Ou',
    'Ae',
    'Ai',
    'Eae',
    'Ao',
    'Au',
    'Aae',
  };
  final endings = consonantEnd.contains(start) ? _consonantEnds : _vowelEnds;
  return '$start${endings[offset]}';
}

// Each syllable occupies a run of slots in a repeating sequence. A slot's
// ordinal within its own syllable, counting all previous cycles, selects
// the next syllable. Expand the small tables once for constant-time lookup.
class _Runs {
  final _slots = <({String text, int length, int offset})>[];

  _Runs(final String pattern, final int defaultLength) {
    for (final item in pattern.split(' ')) {
      final parts = item.split(':');
      final length = parts.length == 1 ? defaultLength : int.parse(parts.last);
      for (var i = 0; i < length; i++) {
        _slots.add((text: parts.first, length: length, offset: i));
      }
    }
  }

  (String, int) operator [](final int index) {
    final slot = _slots[index % _slots.length];
    final cycle = index ~/ _slots.length;
    return (slot.text, cycle * slot.length + slot.offset);
  }
}

// A number after a syllable overrides its usual run length.
final _starts = _Runs(
  'Th Eo Oo Eu:31 Tr Sly:4 Dry Ou Tz:1 Phl:13 Ae:12 Sch Hyp:25 Syst Ai '
  'Kyl:30 Phr:10 Eae:4 Ph Fl Ao:5 Scr:24 Shr:11 Fly:20 Pl Fr Au Pry:3 Pr '
  'Hyph:14 Py:12 Chr Phyl:8 Tyr:25 Bl Cry:5 Gl Br Gr By Aae:5 Myc:2 Gyr:10 '
  'Ly Myl:12 Lych:3 Myn:10 Ch Myr:4 Cl Rh:15 Wh Pyr Cr Syn Str Syr Cy Wr:31 '
  'Hy My Sty:4 Sc Sph Spl:16 A Sh B C D Sk:27 Io Dr E Sl F Sm G H I Sp J '
  'Sq:7 K L Pyth:1 M St N O Ny Lyr:10 P Sw:24 Thr:32 Lys:10 Q R S T Ea U V '
  'W Schr:3 X Ee Y Z:34 Ei Oe',
  _vowelEnds.length,
);
final _vowels = _Runs(
  'o ai a oi:88 ea ie u e ee oo ue:147 i oa:57 au:119 ae:12 oe:39',
  _consonantEnds.length,
);
final _consonants = _Runs(
  'll ss b c d f dg:31 g ng h j k l m n mb p q gn th r s t ch tch:20 v w wh '
  'ck x y z ph sh ct wr:31',
  _vowelEnds.length,
);

final _vowelEnds =
    ('oe io oea oi aa ua eia ae ooe oo a ue ai e iae oae ou uae i ao au o eae '
            'u aea ia ie eou aei ea uia oa aae eau ee')
        .split(' ');
final _consonantEnds =
    ('b scs wsy c d vsky f sms dst g rb h nts ch rd rld k lls ck rgh l rg m n '
            'hm p hn rk q rl r rm s cs wyg rn ct t hs rbs rp tts v wn ms w rr mt x rs '
            'cy y rt z ws lch my ry nks nd sc ng sh nk sk nn ds sm sp ns nt dy ss st '
            'rrs xt nz sy xy rsch rphs sts sys sty th tl tls rds nch rns ts wls rnt '
            'tt rdy rst pps tz tch sks ppy ff sps kh sky ph lts wnst rth ths fs pp ft '
            'ks pr ps pt fy rts ky rshch mly py bb nds wry zz nns ld lf gh lks sly lk '
            'll rph ln bs rsts gs ls vvy lt rks qs rps gy wns lz nth phs')
        .split(' ');
