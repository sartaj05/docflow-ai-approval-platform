import logging

from django.conf import settings
from django.core.mail import send_mail
from django.template.loader import render_to_string
from django.urls import reverse
from django.utils import timezone
from django.utils.html import strip_tags

from apps.accounts.models import EmailVerificationToken, OrganizationInvitation


logger = logging.getLogger(__name__)


def _app_url(path):
    base_url = getattr(settings, "DOCFLOW_APP_URL", "http://127.0.0.1:8000")
    return f"{base_url.rstrip('/')}{path}"


def _send_html_email(*, subject, recipient, template_name, context):
    html_message = render_to_string(template_name, context)
    send_mail(
        subject=subject,
        message=strip_tags(html_message),
        from_email=getattr(settings, "DEFAULT_FROM_EMAIL", None),
        recipient_list=[recipient],
        html_message=html_message,
        fail_silently=False,
    )


def send_email_verification(user):
    EmailVerificationToken.objects.filter(
        user=user,
        used_at__isnull=True,
    ).update(used_at=timezone.now())
    token, raw_token = EmailVerificationToken.issue(user)
    verification_url = _app_url(
        reverse("accounts:verify_email", args=[raw_token])
    )
    try:
        _send_html_email(
            subject="Verify your DocFlow AI email address",
            recipient=user.email,
            template_name="emails/email_verification.html",
            context={
                "email_title": "Verify your email",
                "app_url": _app_url("/"),
                "user": user,
                "verification_url": verification_url,
            },
        )
    except Exception:
        logger.exception("Unable to send email verification to %s", user.email)
    return token


def send_organization_invitation(invitation, raw_token):
    invitation_url = _app_url(
        reverse("accounts:accept_invitation", args=[raw_token])
    )
    try:
        _send_html_email(
            subject=f"You are invited to {invitation.organization.name} on DocFlow AI",
            recipient=invitation.email,
            template_name="emails/organization_invitation.html",
            context={
                "email_title": "Organization invitation",
                "app_url": _app_url("/"),
                "invitation": invitation,
                "invitation_url": invitation_url,
            },
        )
    except Exception:
        logger.exception("Unable to send organization invitation to %s", invitation.email)
    return invitation
