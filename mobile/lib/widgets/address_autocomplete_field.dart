import 'dart:async';

import 'package:flutter/material.dart';

import '../services/places_api.dart';
import '../theme/glide_theme.dart';

class AddressAutocompleteField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onPlaceSelected;
  final String hintText;
  final TextStyle? textStyle;
  final bool dense;
  final String? clearTooltip;

  const AddressAutocompleteField({
    super.key,
    required this.value,
    required this.onChanged,
    this.onPlaceSelected,
    required this.hintText,
    this.textStyle,
    this.dense = false,
    this.clearTooltip,
  });

  @override
  State<AddressAutocompleteField> createState() =>
      _AddressAutocompleteFieldState();
}

class _AddressAutocompleteFieldState extends State<AddressAutocompleteField> {
  final _placesApi = PlacesApi();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  Timer? _debounce;
  List<PlaceSuggestion> _suggestions = [];
  bool _loading = false;
  bool _suppressSearch = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.value;
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(AddressAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text && !_focusNode.hasFocus) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      setState(() => _suggestions = []);
    } else if (_controller.text.trim().length >= 2) {
      _fetchSuggestions(_controller.text);
    }
  }

  void _onTextChanged(String text) {
    widget.onChanged(text);
    setState(() {});
    if (_suppressSearch) {
      _suppressSearch = false;
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _fetchSuggestions(text);
    });
  }

  void _clearAddress() {
    _suppressSearch = true;
    _debounce?.cancel();
    _controller.clear();
    widget.onChanged('');
    setState(() {
      _suggestions = [];
      _loading = false;
    });
    _focusNode.requestFocus();
  }

  Widget? _suffixIcon(GlideColors c) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: c.flow,
          ),
        ),
      );
    }
    if (_controller.text.trim().isEmpty) return null;
    return IconButton(
      tooltip: widget.clearTooltip ?? 'Clear address',
      onPressed: _clearAddress,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      icon: Icon(Icons.close_rounded, size: 18, color: c.ink3),
    );
  }

  Future<void> _fetchSuggestions(String text) async {
    if (text.trim().length < 2) {
      setState(() {
        _suggestions = [];
        _loading = false;
      });
      return;
    }

    setState(() => _loading = true);
    final results = await _placesApi.autocomplete(text);
    if (!mounted) return;
    setState(() {
      _suggestions = results;
      _loading = false;
    });
  }

  void _selectSuggestion(PlaceSuggestion suggestion) {
    _suppressSearch = true;
    _controller.text = suggestion.description;
    widget.onChanged(suggestion.description);
    widget.onPlaceSelected?.call(suggestion.description);
    setState(() => _suggestions = []);
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = GlideTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          decoration: InputDecoration(
            hintText: widget.hintText,
            border: InputBorder.none,
            isDense: widget.dense,
            hintStyle: TextStyle(color: c.ink3),
            suffixIcon: _suffixIcon(c),
          ),
          style:
              widget.textStyle ??
              TextStyle(color: c.ink, fontWeight: FontWeight.w600),
          onChanged: _onTextChanged,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          enableSuggestions: false,
        ),
        if (_suggestions.isNotEmpty && _focusNode.hasFocus)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: c.card2,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: c.ink.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _suggestions.length.clamp(0, 5),
              separatorBuilder: (_, __) => Divider(height: 1, color: c.line),
              itemBuilder: (context, index) {
                final s = _suggestions[index];
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.place_outlined, color: c.flow, size: 20),
                  title: Text(
                    s.mainText.isNotEmpty ? s.mainText : s.description,
                    style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  subtitle: s.secondaryText.isNotEmpty
                      ? Text(
                          s.secondaryText,
                          style: TextStyle(color: c.ink2, fontSize: 13),
                        )
                      : null,
                  onTap: () => _selectSuggestion(s),
                );
              },
            ),
          ),
      ],
    );
  }
}
