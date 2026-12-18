import 'package:flutter/material.dart';
import 'package:jhumka_gira_re/core/errors.dart';

/// Shows an [AppError]'s user message (docs/ERROR_CODES.md) in a snackbar.
void showError(BuildContext context, AppError error) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.code.userMessage)));
