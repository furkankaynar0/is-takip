import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Dört işlemli basit hesap makinesi (+ − × ÷), sırayla işlem yapar.
Future<void> showCalculator(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => Dialog(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 340),
      child: const CalculatorPad(),
    ),
  ),
);

class CalculatorPad extends StatefulWidget {
  const CalculatorPad({super.key});

  @override
  State<CalculatorPad> createState() => _CalculatorPadState();
}

class _CalculatorPadState extends State<CalculatorPad> {
  String _cur = '0';
  double? _acc;
  String? _op;
  bool _fresh = true; // sıradaki rakam ekranı sıfırlasın
  bool _error = false;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  double get _curValue => double.tryParse(_cur.replaceAll(',', '.')) ?? 0;

  static String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'Hata';
    var s = v.toStringAsFixed(8);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    if (s == '-0') s = '0';
    return s.replaceAll('.', ',');
  }

  void _digit(String d) => setState(() {
    if (_error) _clear();
    if (_fresh) {
      _cur = d;
      _fresh = false;
    } else if (_cur.length < 16) {
      _cur = _cur == '0' ? d : _cur + d;
    }
  });

  void _comma() => setState(() {
    if (_error) _clear();
    if (_fresh) {
      _cur = '0,';
      _fresh = false;
    } else if (!_cur.contains(',')) {
      _cur += ',';
    }
  });

  double? _apply(double a, String op, double b) => switch (op) {
    '+' => a + b,
    '−' => a - b,
    '×' => a * b,
    '÷' => b == 0 ? null : a / b,
    _ => b,
  };

  void _operator(String op) => setState(() {
    if (_error) return;
    if (_acc != null && _op != null && !_fresh) {
      final r = _apply(_acc!, _op!, _curValue);
      if (r == null) return _fail();
      _acc = r;
      _cur = _fmt(r);
    } else {
      _acc = _curValue;
    }
    _op = op;
    _fresh = true;
  });

  void _equals() => setState(() {
    if (_error || _acc == null || _op == null) return;
    final r = _apply(_acc!, _op!, _curValue);
    if (r == null) return _fail();
    _cur = _fmt(r);
    _acc = null;
    _op = null;
    _fresh = true;
  });

  void _fail() {
    _cur = 'Hata';
    _error = true;
    _acc = null;
    _op = null;
    _fresh = true;
  }

  void _clear() {
    _cur = '0';
    _acc = null;
    _op = null;
    _fresh = true;
    _error = false;
  }

  void _back() => setState(() {
    if (_error) return _clear();
    if (_fresh) return;
    _cur = _cur.length <= 1 ? '0' : _cur.substring(0, _cur.length - 1);
    if (_cur == '0' || _cur == '-') _fresh = true;
  });

  void _negate() => setState(() {
    if (_error || _cur == '0') return;
    _cur = _cur.startsWith('-') ? _cur.substring(1) : '-$_cur';
  });

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      _digit(ch);
    } else if (ch == ',' || ch == '.') {
      _comma();
    } else if (ch == '+') {
      _operator('+');
    } else if (ch == '-') {
      _operator('−');
    } else if (ch == '*' || ch == 'x') {
      _operator('×');
    } else if (ch == '/') {
      _operator('÷');
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        ch == '=') {
      _equals();
    } else if (k == LogicalKeyboardKey.backspace) {
      _back();
    } else if (k == LogicalKeyboardKey.delete ||
        k == LogicalKeyboardKey.escape) {
      setState(_clear);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _btn(String t, VoidCallback f, {int kind = 0}) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (kind) {
      1 => (cs.primary, cs.onPrimary),
      2 => (cs.secondaryContainer, cs.onSecondaryContainer),
      _ => (cs.surfaceContainerHighest, cs.onSurface),
    };
    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: 52,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: EdgeInsets.zero,
          ),
          onPressed: f,
          child: Text(t, style: const TextStyle(fontSize: 22)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(List<Widget> c) =>
        Row(children: [for (final w in c) Expanded(child: w)]);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _acc == null ? ' ' : '${_fmt(_acc!)} ${_op ?? ''}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _cur,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            row([
              _btn('C', () => setState(_clear), kind: 2),
              _btn('⌫', _back, kind: 2),
              _btn('±', _negate, kind: 2),
              _btn('÷', () => _operator('÷'), kind: 1),
            ]),
            for (final r in [
              ['7', '8', '9', '×'],
              ['4', '5', '6', '−'],
              ['1', '2', '3', '+'],
            ])
              row([
                for (final t in r)
                  if ('0123456789'.contains(t))
                    _btn(t, () => _digit(t))
                  else
                    _btn(t, () => _operator(t), kind: 1),
              ]),
            row([
              _btn('0', () => _digit('0')),
              _btn(',', _comma),
              _btn('=', _equals, kind: 1),
            ]),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kapat'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
