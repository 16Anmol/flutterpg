import 'dart:async';
import 'package:flutter/material.dart';
import '../data/india_locations.dart';

/// State dropdown + type-to-search City field.
/// Pick a state, then type and PICK the city from the suggestions. Only a
/// picked city counts — free text like "abc" is never accepted (the backend
/// re-checks on save). Suggestions come from the backend; if it can't be
/// reached, the bundled list of major cities is used.
class StateCityPicker extends StatefulWidget {
  final String state;
  final String city;
  final ValueChanged<String> onStateChanged;
  final ValueChanged<String> onCityChanged;

  /// Returns city suggestions for (state, query). Optional — if null, the city
  /// field works as plain free-text with no suggestions.
  final Future<List<String>> Function(String state, String query)? citySearch;
  final Color accent;

  const StateCityPicker({
    super.key,
    required this.state,
    required this.city,
    required this.onStateChanged,
    required this.onCityChanged,
    this.citySearch,
    this.accent = const Color(0xFF5C35A0),
  });

  @override
  State<StateCityPicker> createState() => _StateCityPickerState();
}

class _StateCityPickerState extends State<StateCityPicker> {
  late final TextEditingController _cityCtrl;
  final FocusNode _cityFocus = FocusNode();
  Timer? _debounce;
  List<String> _suggestions = [];
  bool _loading = false;
  String _picked = ''; // the city actually chosen from the list
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _cityCtrl = TextEditingController(text: widget.city);
    _picked = widget.city;
    _cityFocus.addListener(() {
      if (_cityFocus.hasFocus && _cityCtrl.text.trim().isEmpty) {
        _search(''); // show the state's cities straight away
      }
      if (!_cityFocus.hasFocus) setState(() => _touched = true);
    });
  }

  bool get _invalid =>
      _cityCtrl.text.trim().isNotEmpty && _cityCtrl.text.trim() != _picked;

  List<String> _localMatches(String q) {
    final all = kIndiaStateCities[widget.state] ?? const <String>[];
    final n = q.toLowerCase();
    if (n.isEmpty) return all;
    return [
      ...all.where((c) => c.toLowerCase().startsWith(n)),
      ...all.where((c) =>
          !c.toLowerCase().startsWith(n) && c.toLowerCase().contains(n)),
    ];
  }

  void _search(String q) {
    _debounce?.cancel();
    if (widget.state.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      setState(() => _loading = true);
      var results = <String>[];
      final search = widget.citySearch;
      if (search != null) {
        try {
          results = await search(widget.state, q);
        } catch (_) {}
      }
      if (results.isEmpty) results = _localMatches(q); // offline fallback
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cityCtrl.dispose();
    _cityFocus.dispose();
    super.dispose();
  }

  void _onCityTyped(String v) {
    // Typing never sets the city — only picking from the list does.
    if (v.trim() != _picked) {
      if (_picked.isNotEmpty) {
        _picked = '';
      }
      widget.onCityChanged('');
    }
    setState(() {});
    _search(v.trim());
  }

  void _pickSuggestion(String city) {
    _cityCtrl.text = city;
    _cityCtrl.selection = TextSelection.collapsed(offset: city.length);
    _picked = city;
    widget.onCityChanged(city);
    setState(() => _suggestions = []);
    _cityFocus.unfocus();
  }

  OutlineInputBorder _border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c));

  InputDecoration _dec(String label,
          {String? hint, Widget? suffix, String? error}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        suffixIcon: suffix,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: _border(const Color(0xFFE0E0E0)),
        enabledBorder: _border(const Color(0xFFE0E0E0)),
        focusedBorder: _border(widget.accent),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: widget.state.isEmpty
              ? null
              : (kIndiaStates.contains(widget.state) ? widget.state : null),
          isExpanded: true,
          decoration: _dec('State'),
          hint: const Text('Select state'),
          items: kIndiaStates
              .map((s) => DropdownMenuItem(
                  value: s, child: Text(s, overflow: TextOverflow.ellipsis)))
              .toList(),
          onChanged: (s) {
            if (s == null) return;
            widget.onStateChanged(s);
            widget.onCityChanged('');
            _cityCtrl.clear();
            _picked = '';
            setState(() => _suggestions = []);
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _cityCtrl,
          focusNode: _cityFocus,
          enabled: widget.state.isNotEmpty,
          onChanged: _onCityTyped,
          decoration: _dec(
            'City',
            hint: widget.state.isEmpty
                ? 'Select a state first'
                : 'Type and pick your city',
            error: _invalid && (_touched || _suggestions.isEmpty) && !_loading
                ? 'Pick your city from the list'
                : null,
            suffix: _loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : (_cityCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _cityCtrl.clear();
                          _picked = '';
                          widget.onCityChanged('');
                          setState(() => _suggestions = []);
                        },
                      )
                    : null),
          ),
        ),
        if (_suggestions.isEmpty &&
            !_loading &&
            _invalid &&
            _cityFocus.hasFocus)
          const Padding(
            padding: EdgeInsets.only(top: 6, left: 4),
            child: Text('No city with that name in this state — check the spelling.',
                style: TextStyle(fontSize: 12, color: Color(0xFFC62828))),
          ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE0E0E0)),
            ),
            child: Column(
              children: _suggestions
                  .take(8)
                  .map((c) => InkWell(
                        onTap: () => _pickSuggestion(c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(children: [
                            Icon(Icons.location_city_rounded,
                                size: 16, color: widget.accent),
                            const SizedBox(width: 10),
                            Expanded(
                                child:
                                    Text(c, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }
}
