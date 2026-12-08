import os

from django import forms
from django.conf import settings

from apps.documents.models import (
    DocumentAttachment,
    validate_document_file_for_organization,
)


class MultipleFileInput(forms.ClearableFileInput):
    allow_multiple_selected = True


class MultipleFileField(forms.FileField):
    def __init__(self, *args, **kwargs):
        kwargs.setdefault("widget", MultipleFileInput())
        super().__init__(*args, **kwargs)

    def clean(self, data, initial=None):
        single_file_clean = super().clean

        if isinstance(data, (list, tuple)):
            return [single_file_clean(file, initial) for file in data]

        return single_file_clean(data, initial)


class DocumentAttachmentUploadForm(forms.Form):
    bundle_name = forms.CharField(
        required=False,
        max_length=150,
        widget=forms.TextInput(
            attrs={
                "class": "form-control",
                "placeholder": "Optional bundle name for this upload",
            }
        ),
        help_text="Give the selected files a shared bundle name.",
    )

    ocr_language = forms.ChoiceField(
        required=False,
        choices=[],
        widget=forms.Select(attrs={"class": "form-select"}),
        help_text="Choose an installed Tesseract language for OCR.",
    )

    translation_language = forms.ChoiceField(
        required=False,
        choices=[],
        widget=forms.Select(attrs={"class": "form-select"}),
        help_text="Optional target language for the translation service.",
    )

    files = MultipleFileField(
        required=True,
        widget=MultipleFileInput(
            attrs={
                "class": "form-control",
                "multiple": True,
            }
        ),
        help_text="Upload one or multiple documents.",
    )

    def __init__(self, *args, organization=None, **kwargs):
        super().__init__(*args, **kwargs)
        self.organization = organization
        ocr_languages = getattr(settings, "OCR_SUPPORTED_LANGUAGES", ["eng"])
        translation_languages = getattr(settings, "TRANSLATION_SUPPORTED_LANGUAGES", ["en"])
        self.fields["ocr_language"].choices = [("", "Default OCR language")] + [
            (language, language) for language in ocr_languages
        ]
        self.fields["translation_language"].choices = [("", "No translation")] + [
            (language, language) for language in translation_languages
        ]

    def clean_files(self):
        files = self.cleaned_data["files"]

        if not isinstance(files, list):
            files = [files]

        for uploaded_file in files:
            try:
                validate_document_file_for_organization(
                    uploaded_file,
                    organization=self.organization,
                )
            except forms.ValidationError:
                raise
            except Exception as error:
                raise forms.ValidationError(
                    f"{uploaded_file.name} could not be validated: {error}"
                )

        return files
    
    
from django import forms


class DocumentReplaceForm(forms.Form):
    file = forms.FileField(
        required=True,
        widget=forms.ClearableFileInput(
            attrs={
                "class": "form-control",
                "accept": ".pdf,.jpg,.jpeg,.png,.doc,.docx",
            }
        ),
        help_text="Upload replacement file. Supported: PDF, JPG, JPEG, PNG, DOC, DOCX.",
    )

    change_note = forms.CharField(
        required=False,
        widget=forms.Textarea(
            attrs={
                "class": "form-control",
                "rows": 4,
                "placeholder": "Optional note explaining why this document is being replaced...",
            }
        ),
    )

    def __init__(self, *args, organization=None, **kwargs):
        super().__init__(*args, **kwargs)
        self.organization = organization

    def clean_file(self):
        uploaded_file = self.cleaned_data["file"]
        validate_document_file_for_organization(
            uploaded_file,
            organization=self.organization,
        )
        return uploaded_file


class VersionRollbackForm(forms.Form):
    reason = forms.CharField(
        required=True,
        widget=forms.Textarea(
            attrs={
                "class": "form-control",
                "rows": 4,
                "placeholder": "Reason for rollback is required...",
            }
        ),
    )
    
class ManualTextCorrectionForm(forms.Form):
    corrected_text = forms.CharField(
        required=True,
        widget=forms.Textarea(
            attrs={
                "class": "form-control correction-textarea",
                "rows": 18,
                "placeholder": "Review and correct extracted/OCR text here...",
            }
        ),
    )
