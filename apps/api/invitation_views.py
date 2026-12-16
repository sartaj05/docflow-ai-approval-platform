from django.core.exceptions import ValidationError
from django.core.validators import validate_email
from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.email_service import send_organization_invitation
from apps.accounts.models import OrganizationInvitation, UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.accounts.services.role_permissions import has_role_permission
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log


MANAGED_INVITATION_ROLES = {
    value for value, _label in UserRole.choices if value != UserRole.SUPER_ADMIN
}


class OrganizationInvitationView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request):
        organization = get_user_organization(request.user)
        if not has_role_permission(request.user, "invitations.manage", organization):
            return Response(
                {"detail": "You do not have permission to send invitations."},
                status=403,
            )
        email = str(request.data.get("email", "")).strip().lower()
        role = str(request.data.get("role", UserRole.STAFF)).strip().upper()
        if not email:
            return Response({"detail": "email is required."}, status=400)
        try:
            validate_email(email)
        except ValidationError:
            return Response({"detail": "A valid email is required."}, status=400)
        if role not in MANAGED_INVITATION_ROLES:
            return Response({"detail": "The requested role is not allowed."}, status=400)
        if organization is None:
            return Response({"detail": "An active organization is required."}, status=400)
        if organization.user_profiles.filter(user__email__iexact=email).exists():
            return Response({"detail": "That email already belongs to this organization."}, status=400)
        if OrganizationInvitation.objects.filter(
            organization=organization,
            email=email,
            accepted_at__isnull=True,
            revoked_at__isnull=True,
            expires_at__gt=timezone.now(),
        ).exists():
            return Response({"detail": "An active invitation already exists for that email."}, status=400)

        invitation, raw_token = OrganizationInvitation.issue(
            organization=organization,
            email=email,
            role=role,
            invited_by=request.user,
        )
        send_organization_invitation(invitation, raw_token)
        create_audit_log(
            request=request,
            organization=organization,
            action=AuditAction.CREATED,
            model_name="OrganizationInvitation",
            object_id=invitation.pk,
            message=f"An invitation was sent to {email}.",
            extra_data={"role": role},
        )
        return Response(
            {
                "id": invitation.pk,
                "email": invitation.email,
                "role": invitation.role,
                "expires_at": invitation.expires_at,
            },
            status=201,
        )

    def get(self, request):
        organization = get_user_organization(request.user)
        if not has_role_permission(request.user, "invitations.manage", organization):
            return Response(
                {"detail": "You do not have permission to view invitations."},
                status=403,
            )
        invitations = OrganizationInvitation.objects.filter(
            organization=organization,
        ).select_related("invited_by", "accepted_user")
        return Response(
            [
                {
                    "id": invitation.pk,
                    "email": invitation.email,
                    "role": invitation.role,
                    "expires_at": invitation.expires_at,
                    "accepted_at": invitation.accepted_at,
                    "revoked_at": invitation.revoked_at,
                }
                for invitation in invitations[:200]
            ]
        )
