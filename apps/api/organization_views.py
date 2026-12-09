from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import OrganizationMembership
from apps.api.permissions import HasActiveWorkspace, get_request_organization


class OrganizationMembershipView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        memberships = OrganizationMembership.objects.select_related(
            "organization"
        ).filter(
            user=request.user,
            is_active=True,
            organization__is_active=True,
        )
        active = get_request_organization(request)
        return Response({
            "active_organization_id": active.pk if active else None,
            "memberships": [
                {
                    "organization_id": membership.organization_id,
                    "organization_name": membership.organization.name,
                    "role": membership.role,
                    "is_default": membership.is_default,
                }
                for membership in memberships
            ],
        })

    def post(self, request):
        organization_id = request.data.get("organization_id")
        membership = OrganizationMembership.objects.select_related(
            "organization"
        ).filter(
            user=request.user,
            organization_id=organization_id,
            is_active=True,
            organization__is_active=True,
        ).first()
        if not membership:
            return Response(
                {"detail": "You are not an active member of that organization."},
                status=403,
            )

        request.session["active_organization_id"] = membership.organization_id
        request.session.modified = True
        return Response({
            "active_organization_id": membership.organization_id,
            "organization_name": membership.organization.name,
            "role": membership.role,
        })
